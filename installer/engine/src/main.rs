#[cfg(not(target_os = "linux"))]
compile_error!("Prata Engine requires Linux.");

mod authorization;
#[cfg(test)]
mod dbus_tests;
mod executor_events;
mod operations;
mod operation_signals;
mod executor;
// PRCR v1 parser and sealed-memfd validation.
mod credential_payload;
mod inventory;
mod plan;
mod preflight;

use inventory::Inventory;
use plan::{PlanError, Plans, Review, Target};
use std::error::Error;
use std::future::pending;
use std::sync::{Arc, Mutex};
use std::time::Instant;
use tokio::sync::Semaphore;
use zbus::Connection;
use zbus::connection::Builder;
use zbus::fdo;
use zbus::message::Header;

const BUS_NAME: &str = "org.prataos.Installer1";
const OBJECT_PATH: &str = "/org/prataos/Installer1";

struct Installer {
    plans: Mutex<Plans>,
    probes: Arc<Semaphore>,
    install_gate: Arc<Semaphore>,
    execution: Arc<executor::ExecutionController>,
    #[cfg(test)]
    test_write_result: Arc<Mutex<Option<bool>>>,
    operations: Arc<Mutex<operations::Operations>>,
    #[cfg(test)]
    test_fixture_ending: Arc<Mutex<executor::FixtureEnding>>,
    #[cfg(test)]
    test_after_accept: Arc<Mutex<Option<std::sync::mpsc::Receiver<()>>>>,
    system_bus: bool,
    write_enabled: bool,
    #[cfg(test)]
    test_target: Option<fn(&str, u64) -> inventory::ReadResult<Target>>,
    #[cfg(test)]
    test_preflight: Option<fn(&Target) -> inventory::ReadResult<String>>,
}

// Drop also runs on early rejection or cancellation of StartInstall.
struct InstallClaimGuard<'a> {
    plans: &'a Mutex<Plans>,
    caller: &'a str,
    plan: &'a plan::Plan,
}

impl Drop for InstallClaimGuard<'_> {
    fn drop(&mut self) {
        if let Ok(mut plans) = self.plans.lock() {
            plans.release_claim(self.caller, self.plan);
        }
    }
}

impl Installer {
    fn new(system_bus: bool) -> Self {
        Self {
            plans: Mutex::default(),
            probes: Arc::new(Semaphore::new(1)),
            install_gate: Arc::new(Semaphore::new(1)),
            execution: Arc::new(executor::ExecutionController::default()),
            #[cfg(test)]
            test_write_result: Arc::new(Mutex::new(None)),
            operations: Arc::new(Mutex::new(operations::Operations::default())),
            #[cfg(test)]
            test_fixture_ending: Arc::new(Mutex::new(executor::FixtureEnding::default())),
            #[cfg(test)]
            test_after_accept: Arc::new(Mutex::new(None)),
            system_bus,
            write_enabled: cfg!(test) && system_bus,
            #[cfg(test)]
            test_target: None,
            #[cfg(test)]
            test_preflight: None,
        }
    }

    fn with_plans<R>(
        &self,
        action: impl FnOnce(&mut Plans) -> Result<R, PlanError>,
    ) -> fdo::Result<R> {
        let mut plans = self
            .plans
            .lock()
            .map_err(|_| fdo::Error::Failed("Plan store unavailable".into()))?;
        action(&mut plans).inspect_err(|error| {
            eprintln!("prata-engine: plan rejected: {error:?}");
        }).map_err(|error| match error {
            PlanError::Capacity => fdo::Error::LimitsExceeded("Too many pending plans".into()),
            PlanError::Unavailable => {
                fdo::Error::InvalidArgs("Plan unavailable, expired or already used".into())
            }
            PlanError::IncorrectConfirmation => {
                fdo::Error::InvalidArgs("Confirmation does not match the plan".into())
            }
            PlanError::TargetChanged => {
                fdo::Error::AccessDenied("Destination identity changed".into())
            }
        })
    }

    async fn probe<T: Send + 'static>(
        &self,
        read: impl FnOnce() -> inventory::ReadResult<T> + Send + 'static,
    ) -> fdo::Result<inventory::ReadResult<T>> {
        let permit = Arc::clone(&self.probes)
            .try_acquire_owned()
            .map_err(|_| fdo::Error::LimitsExceeded("Storage inventory is busy".into()))?;
        tokio::task::spawn_blocking(move || {
            let _permit = permit;
            read()
        })
        .await
        .map_err(|_| fdo::Error::Failed("Inventory worker failed".into()))
    }

    async fn target(&self, device_id: String, size: u64) -> fdo::Result<Target> {
        let read = inventory::read_target;
        #[cfg(test)]
        let read = self.test_target.unwrap_or(read);
        self.probe(move || read(&device_id, size))
            .await?
            .map_err(|_| {
                eprintln!("prata-engine: destination rejected by inventory");
                fdo::Error::AccessDenied("Destination is ineligible, unavailable or changed".into())
            })
    }

    async fn verify_preflight(&self, target: Target) -> fdo::Result<String> {
        let verify = preflight::verify;
        #[cfg(test)]
        let verify = self.test_preflight.unwrap_or(verify);
        self.probe(move || verify(&target)).await?.map_err(|err| {
            eprintln!("prata-engine: {err}");
            fdo::Error::Failed("Could not verify the signed release preflight".into())
        })
    }
}

// Select signal declarations before zbus expands the interface. Applying
// cfg(test) to individual signals leaves generated trait items in production.
macro_rules! define_installer_interface {
    ($($signals:tt)*) => {
#[zbus::interface(name = "org.prataos.Installer1")]
impl Installer {
    #[zbus(out_args("inventory"))]
    async fn get_inventory(&self) -> fdo::Result<(Inventory,)> {
        let result = self.probe(inventory::read).await?;
        result.map(|inventory| (inventory,)).map_err(|err| {
            eprintln!("prata-engine: {err}");
            fdo::Error::Failed("Could not read storage inventory".into())
        })
    }

    #[zbus(out_args("review"))]
    async fn prepare(
        &self,
        #[zbus(header)] header: Header<'_>,
        device_id: String,
        expected_size_bytes: u64,
    ) -> fdo::Result<(Review,)> {
        let caller = authorization::caller(&header)?;
        let target = self.target(device_id, expected_size_bytes).await?;
        let id = std::fs::read_to_string("/proc/sys/kernel/random/uuid")
            .map_err(|_| fdo::Error::Failed("Could not allocate a plan ID".into()))?;
        self.with_plans(|plans| {
            plans.prepare(
                &caller,
                id.trim().to_owned(),
                target,
                authorization::Action::Simulate,
                Instant::now(),
            )
        })
        .map(|review| (review,))
    }


    #[zbus(out_args("review"))]
    async fn prepare_install(
        &self,
        #[zbus(header)] header: Header<'_>,
        device_id: String,
        expected_size_bytes: u64,
        hostname: String,
        user: String,
        full_name: String,
        keyboard: String,
    ) -> fdo::Result<(Review,)> {
        if !self.system_bus {
            return Err(fdo::Error::AccessDenied(
                "Installation requires the system bus".into(),
            ));
        }

        if !self.write_enabled {
            return Err(fdo::Error::AccessDenied("Installation route is disabled".into()));
        }

        let caller = authorization::caller(&header)?;
        let options = plan::InstallOptions::with_profile(hostname, user, full_name, keyboard)
            .ok_or_else(|| fdo::Error::InvalidArgs("Invalid installation options".into()))?;
        let target = self.target(
            device_id,
            expected_size_bytes,
        ).await?;

        let id = std::fs::read_to_string(
            "/proc/sys/kernel/random/uuid"
        ).map_err(|_| fdo::Error::Failed(
            "Could not allocate a plan ID".into()
        ))?;

        self.with_plans(|plans| {
            plans.prepare_install(
                &caller,
                id.trim().to_owned(),
                target,
                options,
                Instant::now(),
            )
        }).map(|review| (review,))
    }

    #[zbus(out_args("operation_id"))]
    async fn start_install(
        &self,
        #[zbus(header)] header: Header<'_>,
        #[zbus(connection)] connection: &Connection,
        plan_id: &str,
        confirmation: &str,
        allow_interaction: bool,
        credentials_fd: zbus::zvariant::OwnedFd,
    ) -> fdo::Result<String> {
        if !self.system_bus {
            return Err(fdo::Error::AccessDenied(
                "Installation requires the system bus".into(),
            ));
        }

        if !self.write_enabled {
            return Err(fdo::Error::AccessDenied("Installation route is disabled".into()));
        }

        let caller = authorization::caller(&header)?;

        // Inspect only the sealed descriptor and PRCR header.
        let pending = credential_payload::SealedCredentials::new(
            credentials_fd.into()
        ).map_err(|_| fdo::Error::InvalidArgs(
            "Invalid credential descriptor".into()
        ))?;

        // Exclusive admission while this request is active.
        let _permit = self.install_gate.clone()
            .try_acquire_owned()
            .map_err(|_| fdo::Error::LimitsExceeded(
                "Installation already active".into()
            ))?;

        let plan = self.with_plans(|plans| {
            plans.claim(
                &caller,
                plan_id,
                confirmation,
                authorization::Action::Write,
                Instant::now(),
            )
        })?;

        let _claim_guard = InstallClaimGuard { plans: &self.plans, caller: &caller, plan: &plan };
        let options = plan.install_options().cloned().ok_or_else(|| {
            fdo::Error::InvalidArgs("Missing installation options".into())
        })?;
        if let authorization::Authorization::Dismissed =
            authorization::authorize(
                connection,
                &caller,
                plan.action(),
                allow_interaction,
            ).await?
        {
            return Err(fdo::Error::AccessDenied(
                "Installation authorization cancelled".into()
            ));
        }

        // Passwords are read only after authorization.
        let payload = pending.read_after_authorization()
            .map_err(|error| {
                eprintln!("prata-engine: credential payload rejected: {error:?}");
                fdo::Error::InvalidArgs("Invalid credential payload".into())
            })?;

        let current = self.target(
            plan.target.device_id.clone(),
            plan.target.size_bytes,
        ).await?;

        if current != plan.target {
            return Err(fdo::Error::AccessDenied(
                "Destination identity changed".into()
            ));
        }

        let digest = self.verify_preflight(current).await?;

        let current = self.target(
            plan.target.device_id.clone(),
            plan.target.size_bytes,
        ).await?;

        self.with_plans(|plans| {
            plans.complete(
                &caller,
                &plan,
                &current,
                Instant::now(),
            )
        })?;
        drop(_claim_guard);

        let operation_id = std::fs::read_to_string("/proc/sys/kernel/random/uuid")
            .map_err(|_| fdo::Error::Failed("Could not allocate an operation ID".into()))?;
        let operation_id = operation_id.trim().to_owned();
        let confirmation = confirmation.to_owned();
        let controller = Arc::clone(&self.execution);
        #[cfg(test)]
        let result = Arc::clone(&self.test_write_result);
        let (accepted_tx, accepted_rx) = tokio::sync::oneshot::channel();
        let operations = Arc::clone(&self.operations);
        let worker_id = operation_id.clone();
        #[cfg(test)]
        let ending = *self.test_fixture_ending.lock().map_err(|_| {
            fdo::Error::Failed("QA fixture unavailable".into())
        })?;
        #[cfg(test)]
        let after_accept = self.test_after_accept.lock().map_err(|_| {
            fdo::Error::Failed("QA fixture unavailable".into())
        })?.take();
        let notifications = operation_signals::channel(
            connection.clone(), caller.clone(), operation_id.clone(),
        );
        // The worker owns the admission permit until the child is reaped. Losing
        // the D-Bus caller or the receiver does not cancel the worker.
        let _worker = tokio::task::spawn_blocking(move || {
            let _permit = _permit;
            // An unexpected unwind must not leave a permanent running snapshot.
            // Reaping cannot be proven in that case: retain admission fail-closed.
            let monitored = std::panic::catch_unwind(std::panic::AssertUnwindSafe(|| {
                let accepted = |accepted: bool| {
                    let registered = accepted && operations.lock().is_ok_and(|mut store| {
                        store.begin(&worker_id, &caller)
                    });
                    let _ = accepted_tx.send(registered);
                    #[cfg(test)]
                    if registered {
                        if let Some(gate) = after_accept {
                            let _ = gate.recv_timeout(std::time::Duration::from_secs(10));
                        }
                    }
                };
                let on_phase = |phase| {
                    let recorded = operations.lock().is_ok_and(|mut store| {
                        store.phase(&worker_id, phase)
                    });
                    if recorded {
                        operation_signals::publish(&notifications,
                            operation_signals::Notification::Phase(operations::phase_name(phase)));
                    }
                };
                #[cfg(test)]
                let outcome = executor::run_write_fixture(
                    &controller, &current, &digest, &options, &confirmation,
                    payload, ending, accepted, on_phase,
                );
                #[cfg(not(test))]
                let outcome = executor::run_system_write(
                    &controller, &current, &digest, &options, &confirmation,
                    payload, accepted, on_phase,
                );
                outcome
            }));
            let outcome = match monitored {
                Ok(outcome) => outcome,
                Err(_) => {
                    // The child might still exist. Do not admit another launch.
                    std::mem::forget(_permit);
                    eprintln!("prata-engine: executor monitoring interrupted");
                    Some(executor_events::Outcome::Indeterminate)
                }
            };
            #[cfg(test)]
            let success = matches!(&outcome, Some(executor_events::Outcome::Succeeded));
            let terminal = operations.lock().ok().and_then(|mut store| {
                if store.finish(&worker_id, outcome.unwrap_or(executor_events::Outcome::Indeterminate)) {
                    store.get(&worker_id, &caller)
                } else { None }
            });
            if let Some((status, _, code)) = terminal {
                operation_signals::publish(&notifications,
                    operation_signals::Notification::Finished(status, code));
            }
            #[cfg(test)]
            if let Ok(mut result) = result.lock() { *result = Some(success); }
        });
        match accepted_rx.await {
            Ok(true) => Ok(operation_id),
            _ => Err(fdo::Error::Failed("Executor launch was not accepted".into())),
        }
    }

    $($signals)*

    // Read of an accepted operation. The unique bus name is the owner.
    #[zbus(out_args("operation"))]
    fn get_operation(
        &self,
        #[zbus(header)] header: Header<'_>,
        operation_id: &str,
    ) -> fdo::Result<(operations::Snapshot,)> {
        if !self.system_bus {
            return Err(fdo::Error::AccessDenied("Installation requires the system bus".into()));
        }
        if !self.write_enabled {
            return Err(fdo::Error::AccessDenied("Installation route is disabled".into()));
        }

        let caller = authorization::caller(&header)?;
        let store = self.operations.lock().map_err(|_| fdo::Error::Failed("Operation store unavailable".into()))?;
        store.get(operation_id, &caller).map(|snapshot| (snapshot,))
            .ok_or_else(|| fdo::Error::AccessDenied("Operation unavailable".into()))
    }

    #[zbus(out_args("status"))]
    async fn start_test(
        &self,
        #[zbus(header)] header: Header<'_>,
        #[zbus(connection)] connection: &Connection,
        plan_id: &str,
        confirmation: &str,
        allow_interaction: bool,
    ) -> fdo::Result<(&'static str,)> {
        if !self.system_bus {
            return Err(fdo::Error::AccessDenied(
                "Simulation authorization requires the system bus".into(),
            ));
        }
        let caller = authorization::caller(&header)?;
        let plan = self.with_plans(|plans| {
            plans.claim(
                &caller,
                plan_id,
                confirmation,
                authorization::Action::Simulate,
                Instant::now(),
            )
        })?;
        if let authorization::Authorization::Dismissed = authorization::authorize(
            connection,
            &caller,
            plan.action(),
            allow_interaction,
        )
        .await?
        {
            return Ok(("cancelled",));
        }
        let current = self
            .target(plan.target.device_id.clone(), plan.target.size_bytes)
            .await?;
        if current != plan.target {
            return Err(fdo::Error::AccessDenied(
                "Destination identity changed".into(),
            ));
        }
        let _verified_digest = self.verify_preflight(current).await?;
        let current = self
            .target(plan.target.device_id.clone(), plan.target.size_bytes)
            .await?;
        self.with_plans(|plans| plans.complete(&caller, &plan, &current, Instant::now()))?;
        // The simulation calls only the read-only preflight.
        Ok(("simulated",))
    }
}
    };
}

define_installer_interface! {
    // Introspection declarations. The relay uses directed Connection::emit_signal
    // calls, never a broadcast emitter.
    #[zbus(signal)]
    async fn operation_phase(
        emitter: &zbus::object_server::SignalEmitter<'_>,
        operation_id: &str,
        phase: &str,
    ) -> zbus::Result<()>;

    #[zbus(signal)]
    async fn operation_finished(
        emitter: &zbus::object_server::SignalEmitter<'_>,
        operation_id: &str,
        status: &str,
        error_code: &str,
    ) -> zbus::Result<()>;
}

#[tokio::main(flavor = "current_thread")]
async fn main() -> Result<(), Box<dyn Error + Send + Sync>> {
    let args: Vec<_> = std::env::args().skip(1).collect();
    let (bus, system_bus, write_enabled) = match args.as_slice() {
        [arg] if arg == "--inspect" => {
            println!("{}", serde_json::to_string_pretty(&inventory::read()?)?);
            return Ok(());
        }
        [arg] if arg == "--session" => (Builder::session()?, false, false),
        [arg] if arg == "--system" => (Builder::system()?, true, false),
        [arg] if arg == "--system-install" => {
            if unsafe { libc::geteuid() } != 0 {
                return Err("installation service requires root".into());
            }
            (Builder::system()?, true, true)
        }
        _ => {
            return Err("usage: prata-engine --inspect | --session | --system | --system-install".into());
        }
    };
    let mut installer = Installer::new(system_bus);
    installer.write_enabled = write_enabled;
    let _connection = bus
        .name(BUS_NAME)?
        .serve_at(OBJECT_PATH, installer)?
        .build()
        .await?;
    pending::<()>().await;
    Ok(())
}
