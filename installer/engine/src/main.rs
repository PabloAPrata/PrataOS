#[cfg(not(target_os = "linux"))]
compile_error!("Prata Engine requires Linux.");

mod authorization;
#[cfg(test)]
mod dbus_tests;
// Exercise the reader without starting the executor until the privileged launcher is wired.
#[cfg(test)]
mod executor_events;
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
    system_bus: bool,
    #[cfg(test)]
    test_target: Option<fn(&str, u64) -> inventory::ReadResult<Target>>,
    #[cfg(test)]
    test_preflight: Option<fn(&Target) -> inventory::ReadResult<()>>,
}

impl Installer {
    fn new(system_bus: bool) -> Self {
        Self {
            plans: Mutex::default(),
            probes: Arc::new(Semaphore::new(1)),
            system_bus,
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
        action(&mut plans).map_err(|error| match error {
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
                fdo::Error::AccessDenied("Destination is ineligible, unavailable or changed".into())
            })
    }

    async fn verify_preflight(&self, target: Target) -> fdo::Result<()> {
        let verify = preflight::verify;
        #[cfg(test)]
        let verify = self.test_preflight.unwrap_or(verify);
        self.probe(move || verify(&target)).await?.map_err(|err| {
            eprintln!("prata-engine: {err}");
            fdo::Error::Failed("Could not verify the signed Core preflight".into())
        })
    }
}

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
            plans.prepare(&caller, id.trim().to_owned(), target, Instant::now())
        })
        .map(|review| (review,))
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
        let plan =
            self.with_plans(|plans| plans.claim(&caller, plan_id, confirmation, Instant::now()))?;
        if let authorization::Authorization::Dismissed = authorization::authorize(
            connection,
            &caller,
            authorization::Action::Simulate,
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
        self.verify_preflight(current).await?;
        let current = self
            .target(plan.target.device_id.clone(), plan.target.size_bytes)
            .await?;
        self.with_plans(|plans| plans.complete(&caller, &plan, &current, Instant::now()))?;
        // The only Bash call is the read-only preflight; there is no apply route.
        Ok(("simulated",))
    }
}

#[tokio::main(flavor = "current_thread")]
async fn main() -> Result<(), Box<dyn Error + Send + Sync>> {
    let args: Vec<_> = std::env::args().skip(1).collect();
    let (bus, system_bus) = match args.as_slice() {
        [arg] if arg == "--inspect" => {
            println!("{}", serde_json::to_string_pretty(&inventory::read()?)?);
            return Ok(());
        }
        [arg] if arg == "--session" => (Builder::session()?, false),
        [arg] if arg == "--system" => (Builder::system()?, true),
        _ => {
            return Err("usage: prata-engine --inspect | --session | --system".into());
        }
    };
    let _connection = bus
        .name(BUS_NAME)?
        .serve_at(OBJECT_PATH, Installer::new(system_bus))?
        .build()
        .await?;
    pending::<()>().await;
    Ok(())
}
