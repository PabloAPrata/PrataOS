use super::*;
use std::collections::HashMap;
use std::sync::atomic::{AtomicBool, AtomicU64, AtomicUsize, Ordering};
use zbus::Proxy;
use zbus::zvariant::{OwnedValue, Value};

const DEVICE: &str = "wwn-prata-fixture";
const SIZE: u64 = 9_000_000_000;
static DISK_SEQUENCE: AtomicU64 = AtomicU64::new(1);
static PREFLIGHT_OK: AtomicBool = AtomicBool::new(true);
static REPLACE_DURING_PREFLIGHT: AtomicBool = AtomicBool::new(false);

fn fixture(id: &str, size: u64) -> inventory::ReadResult<Target> {
    assert_eq!((id, size), (DEVICE, SIZE));
    Ok(Target {
        device_id: id.to_owned(),
        kernel_path: "/dev/prata-fixture".to_owned(),
        model: "Prata test disk".to_owned(),
        size_bytes: size,
        disk_sequence: DISK_SEQUENCE.load(Ordering::Relaxed),
    })
}

fn preflight_fixture(target: &Target) -> inventory::ReadResult<String> {
    assert_eq!(
        (target.device_id.as_str(), target.size_bytes),
        (DEVICE, SIZE)
    );
    if !PREFLIGHT_OK.load(Ordering::Relaxed) {
        return Err(std::io::Error::other("Untrusted manifest fixture").into());
    }
    if REPLACE_DURING_PREFLIGHT.load(Ordering::Relaxed) {
        DISK_SEQUENCE.fetch_add(1, Ordering::Relaxed);
    }
    Ok("a".repeat(64))
}

struct TestAuthority {
    caller: String,
    replace_disk: Arc<AtomicBool>,
    dismiss: Arc<AtomicBool>,
    approve_write: Arc<AtomicBool>,
    write_checks: Arc<AtomicUsize>,
}

#[zbus::interface(name = "org.freedesktop.PolicyKit1.Authority")]
impl TestAuthority {
    fn check_authorization(
        &self,
        subject: (String, HashMap<String, OwnedValue>),
        action: &str,
        details: HashMap<String, String>,
        flags: u32,
        cancellation_id: &str,
    ) -> ((bool, bool, HashMap<String, String>),) {
        assert_eq!(subject.0, "system-bus-name");
        let name = subject.1.get("name").expect("D-Bus subject name");
        assert!(matches!(&**name, Value::Str(value) if value.as_str() == self.caller));
        let write = match action {
            "org.prataos.installer.simulate" => false,
            "org.prataos.installer.write" => {
                self.write_checks.fetch_add(1, Ordering::Relaxed);
                true
            }
            _ => panic!("unexpected Polkit action {action}"),
        };
        assert!(details.is_empty());
        assert!(cancellation_id.is_empty());
        assert!(flags <= 1);
        if flags == 1 && self.dismiss.load(Ordering::Relaxed) {
            return ((
                false,
                false,
                HashMap::from([("polkit.dismissed".into(), "true".into())]),
            ),);
        }
        if write {
            return ((
                flags == 1 && self.approve_write.load(Ordering::Relaxed),
                flags == 0,
                HashMap::new(),
            ),);
        }
        if flags == 1 && self.replace_disk.load(Ordering::Relaxed) {
            DISK_SEQUENCE.fetch_add(1, Ordering::Relaxed);
        }
        ((flags == 1, flags == 0, HashMap::new()),)
    }
}

async fn prepare(client: &Proxy<'_>) -> (String, String) {
    type Review = (String, String, String, u64, u32, u64, Vec<String>, String);
    let ((id, device, _, size, ttl, esp, layout, confirmation),): (Review,) =
        client.call("Prepare", &(DEVICE, SIZE)).await.unwrap();
    assert_eq!((device.as_str(), size), (DEVICE, SIZE));
    assert_eq!((ttl, esp), (120, 2 * 1024 * 1024 * 1024));
    assert!(layout.contains(&"btrfs".to_owned()));
    (id, confirmation)
}

#[tokio::test]
#[ignore = "run with PRATA_TEST_PRIVATE_BUS=1 under dbus-run-session"]
async fn plan_and_simulation_use_polkit_and_recheck_the_disk() {
    assert_eq!(std::env::var("PRATA_TEST_PRIVATE_BUS").as_deref(), Ok("1"));
    let primary = Connection::session().await.unwrap();
    let other = Connection::session().await.unwrap();
    let replace_disk = Arc::new(AtomicBool::new(false));
    let dismiss = Arc::new(AtomicBool::new(false));
    let approve_write = Arc::new(AtomicBool::new(false));
    let write_checks = Arc::new(AtomicUsize::new(0));
    let _authority = Builder::session()
        .unwrap()
        .name("org.freedesktop.PolicyKit1")
        .unwrap()
        .serve_at(
            "/org/freedesktop/PolicyKit1/Authority",
            TestAuthority {
                caller: primary.unique_name().unwrap().to_string(),
                replace_disk: Arc::clone(&replace_disk),
                dismiss: Arc::clone(&dismiss),
                approve_write: Arc::clone(&approve_write),
                write_checks: Arc::clone(&write_checks),
            },
        )
        .unwrap()
        .build()
        .await
        .unwrap();
    let mut installer = Installer::new(true);
    installer.test_target = Some(fixture);
    installer.test_preflight = Some(preflight_fixture);
    let install_gate = Arc::clone(&installer.install_gate);
    let write_result = Arc::clone(&installer.test_write_result);
    let operations = Arc::clone(&installer.operations);
    let ending = Arc::clone(&installer.test_fixture_ending);
    let after_accept = Arc::clone(&installer.test_after_accept);
    let _engine = Builder::session()
        .unwrap()
        .name(BUS_NAME)
        .unwrap()
        .serve_at(OBJECT_PATH, installer)
        .unwrap()
        .build()
        .await
        .unwrap();
    let client = Proxy::new(&primary, BUS_NAME, OBJECT_PATH, BUS_NAME)
        .await
        .unwrap();
    let stranger = Proxy::new(&other, BUS_NAME, OBJECT_PATH, BUS_NAME)
        .await
        .unwrap();

    let (id, confirmation) = prepare(&client).await;
    let error = stranger
        .call::<_, _, String>("StartTest", &(&id, &confirmation, true))
        .await
        .unwrap_err();
    assert!(error.to_string().contains("Plan unavailable"));
    let error = client
        .call::<_, _, String>("StartTest", &(&id, &confirmation, false))
        .await
        .unwrap_err();
    assert!(error.to_string().contains("Polkit authentication required"));

    dismiss.store(true, Ordering::Relaxed);
    PREFLIGHT_OK.store(false, Ordering::Relaxed);
    let (id, confirmation) = prepare(&client).await;
    let status: String = client
        .call("StartTest", &(&id, &confirmation, true))
        .await
        .unwrap();
    assert_eq!(status, "cancelled");
    let error = client
        .call::<_, _, String>("StartTest", &(&id, &confirmation, true))
        .await
        .unwrap_err();
    assert!(error.to_string().contains("Plan unavailable"));
    dismiss.store(false, Ordering::Relaxed);
    PREFLIGHT_OK.store(true, Ordering::Relaxed);

    replace_disk.store(true, Ordering::Relaxed);
    let (id, confirmation) = prepare(&client).await;
    let error = client
        .call::<_, _, String>("StartTest", &(&id, &confirmation, true))
        .await
        .unwrap_err();
    assert!(error.to_string().contains("Destination identity changed"));

    replace_disk.store(false, Ordering::Relaxed);
    PREFLIGHT_OK.store(false, Ordering::Relaxed);
    let (id, confirmation) = prepare(&client).await;
    let error = client
        .call::<_, _, String>("StartTest", &(&id, &confirmation, true))
        .await
        .unwrap_err();
    assert!(
        error
            .to_string()
            .contains("Could not verify the signed release preflight")
    );

    PREFLIGHT_OK.store(true, Ordering::Relaxed);
    REPLACE_DURING_PREFLIGHT.store(true, Ordering::Relaxed);
    let (id, confirmation) = prepare(&client).await;
    let error = client
        .call::<_, _, String>("StartTest", &(&id, &confirmation, true))
        .await
        .unwrap_err();
    assert!(error.to_string().contains("Destination identity changed"));

    REPLACE_DURING_PREFLIGHT.store(false, Ordering::Relaxed);
    let (id, confirmation) = prepare(&client).await;
    let status: String = client
        .call("StartTest", &(&id, &confirmation, true))
        .await
        .unwrap();
    assert_eq!(status, "simulated");
    let error = client
        .call::<_, _, String>("StartTest", &(&id, &confirmation, true))
        .await
        .unwrap_err();
    assert!(error.to_string().contains("Plan unavailable"));

    // StartTest, including its successful preflight, only requested simulation.
    assert_eq!(write_checks.load(Ordering::Relaxed), 0);
    let sender = primary.unique_name().unwrap().as_str();
    let request_write = |interact| {
        authorization::authorize(&primary, sender, authorization::Action::Write, interact)
    };
    assert!(matches!(
        request_write(false).await,
        Err(fdo::Error::AccessDenied(message)) if message == "Polkit authentication required"
    ));
    assert!(matches!(
        request_write(true).await,
        Err(fdo::Error::AccessDenied(message)) if message == "Polkit denied writing to the destination disk"
    ));

    dismiss.store(true, Ordering::Relaxed);
    assert!(matches!(
        request_write(true).await,
        Ok(authorization::Authorization::Dismissed)
    ));
    dismiss.store(false, Ordering::Relaxed);
    approve_write.store(true, Ordering::Relaxed);
    assert!(matches!(
        request_write(true).await,
        Ok(authorization::Authorization::Approved)
    ));
    assert_eq!(write_checks.load(Ordering::Relaxed), 4);


    async fn prepare_write(client: &Proxy<'_>) -> (String, String) {
        type Review = (
            String, String, String, u64,
            u32, u64, Vec<String>, String
        );

        let ((id, device, _, size, _, _, _, confirmation),):
            (Review,) = client.call(
                "PrepareInstall", &(DEVICE, SIZE, "prata-qa", "prataqa", "Prata QA", "us-intl")
            ).await.unwrap();

        assert_eq!(device, DEVICE);
        assert_eq!(size, SIZE);

        assert_eq!(
            confirmation,
            format!("FORMATAR {} {}", DEVICE, SIZE)
        );

        (id, confirmation)
    }

    async fn start_write(
        client: &Proxy<'_>,
        id: &str,
        confirmation: &str,
        interactive: bool,
        sealed: bool,
    ) -> zbus::Result<String> {
        let fd: zbus::zvariant::OwnedFd =
            credential_transport_fixture(sealed).into();

        client.call(
            "StartInstall",
            &(id, confirmation, interactive, fd)
        ).await
    }

    let launches = || {
        executor::WRITE_FIXTURE_CALLS.load(Ordering::SeqCst)
    };

    let baseline = launches();

    // Invalid non-secret options fail before authorization or launch.
    assert!(client.call::<_, _, ((String, String, String, u64, u32, u64, Vec<String>, String),)>(
        "PrepareInstall", &(DEVICE, SIZE, "prata-qa", "root", "Prata QA", "us-intl")
    ).await.is_err());
    assert_eq!(write_checks.load(Ordering::Relaxed), 4);
    assert_eq!(launches(), baseline);

    // Reject a simulation plan on the write route.
    let (id, confirmation) = prepare(&client).await;

    assert!(start_write(
        &client, &id, &confirmation, true, true
    ).await.is_err());

    // Reject a write plan on the simulation route.
    let (id, confirmation) = prepare_write(&client).await;

    assert!(client.call::<_, _, String>(
        "StartTest",
        &(&id, &confirmation, true)
    ).await.is_err());

    // Reject a different caller.
    let (id, confirmation) = prepare_write(&client).await;

    assert!(start_write(
        &stranger, &id, &confirmation, true, true
    ).await.is_err());

    // Reject incorrect confirmation.
    let (id, _) = prepare_write(&client).await;

    assert!(start_write(
        &client, &id, "INCORRETO", true, true
    ).await.is_err());

    // Reject an unsealed FD before authorization.
    let (id, confirmation) = prepare_write(&client).await;

    assert!(start_write(
        &client, &id, &confirmation, true, false
    ).await.is_err());

    assert_eq!(write_checks.load(Ordering::Relaxed), 4);
    assert_eq!(launches(), baseline);

    // Polkit denial.
    approve_write.store(false, Ordering::Relaxed);

    let (id, confirmation) = prepare_write(&client).await;

    assert!(start_write(
        &client, &id, &confirmation, true, true
    ).await.is_err());

    assert_eq!(write_checks.load(Ordering::Relaxed), 5);
    assert_eq!(launches(), baseline);

    // A denied plan cannot be reused.
    assert!(start_write(
        &client, &id, &confirmation, true, true
    ).await.is_err());

    assert_eq!(write_checks.load(Ordering::Relaxed), 5);

    // Polkit cancellation.
    dismiss.store(true, Ordering::Relaxed);

    let (id, confirmation) = prepare_write(&client).await;

    let error = start_write(
        &client, &id, &confirmation, true, true
    ).await.unwrap_err();

    assert!(error.to_string().contains("cancelled"));
    assert_eq!(write_checks.load(Ordering::Relaxed), 6);
    assert_eq!(launches(), baseline);

    dismiss.store(false, Ordering::Relaxed);
    approve_write.store(true, Ordering::Relaxed);

    // Authorization succeeds, but signed preflight fails.
    PREFLIGHT_OK.store(false, Ordering::Relaxed);

    let (id, confirmation) = prepare_write(&client).await;

    assert!(start_write(
        &client, &id, &confirmation, true, true
    ).await.is_err());

    assert_eq!(launches(), baseline);

    PREFLIGHT_OK.store(true, Ordering::Relaxed);

    // Disk identity changes during preflight.
    REPLACE_DURING_PREFLIGHT.store(true, Ordering::Relaxed);

    let (id, confirmation) = prepare_write(&client).await;

    assert!(start_write(
        &client, &id, &confirmation, true, true
    ).await.is_err());

    assert_eq!(launches(), baseline);

    REPLACE_DURING_PREFLIGHT.store(false, Ordering::Relaxed);

    // Subscribe before StartInstall: a fast fixture may emit before its reply.
    use futures_lite::stream::StreamExt;
    let mut owner_signals = client.receive_all_signals().await.unwrap();
    let mut other_signals = stranger.receive_all_signals().await.unwrap();

    // Valid authorized installation fixture.
    let (id, confirmation) = prepare_write(&client).await;

    // A busy admission fails before claiming this plan or checking Polkit.
    let permit = install_gate.clone().try_acquire_owned().unwrap();
    let checks = write_checks.load(Ordering::Relaxed);
    let error = start_write(&client, &id, &confirmation, true, true).await.unwrap_err();
    assert!(error.to_string().contains("Installation already active"));
    assert_eq!(write_checks.load(Ordering::Relaxed), checks);
    assert_eq!(launches(), baseline);
    drop(permit);

    let result = start_write(
        &client, &id, &confirmation, true, true
    ).await.unwrap();

    assert_ne!(result, id);
    assert_eq!(result.len(), 36);
    assert_eq!(launches(), baseline + 1);
    let (snapshot,): (operations::Snapshot,) = client.call("GetOperation", &(&result,)).await.unwrap();
    assert!(matches!(snapshot.0.as_str(), "running" | "succeeded"));
    let denied = stranger.call::<_, _, (operations::Snapshot,)>("GetOperation", &(&result,)).await.unwrap_err();
    let unknown = stranger.call::<_, _, (operations::Snapshot,)>("GetOperation", &("unknown",)).await.unwrap_err();
    assert!(denied.to_string().contains("Operation unavailable"));
    assert!(unknown.to_string().contains("Operation unavailable"));
    // The reply is acceptance only. Wait for reaping before checking success.
    let permit = install_gate.clone().acquire_owned().await.unwrap();
    assert_eq!(*write_result.lock().unwrap(), Some(true));
    drop(permit);
    let (final_state,): (operations::Snapshot,) = client.call("GetOperation", &(&result,)).await.unwrap();
    assert_eq!(final_state.0, "succeeded");
    assert_eq!(final_state.1, ["validate", "verify_media", "storage", "deploy", "configure", "boot", "finalize"]);
    assert_eq!(final_state.2, "-");
    let (repeated,): (operations::Snapshot,) = client.call("GetOperation", &(&result,)).await.unwrap();
    assert_eq!(repeated, final_state);

    // The owner receives all seven ordered phases and exactly one terminal.
    for phase in &final_state.1 {
        let message = owner_signals.next().await.expect("missing phase signal");
        let header = message.header();
        assert_eq!(header.member().unwrap().as_str(), "OperationPhase");
        assert_eq!(header.destination().unwrap().as_str(), primary.unique_name().unwrap().as_str());
        let body: (String, String) = message.body().deserialize().unwrap();
        assert_eq!(body, (result.clone(), phase.clone()));
    }
    let message = owner_signals.next().await.expect("missing terminal signal");
    let header = message.header();
    assert_eq!(header.member().unwrap().as_str(), "OperationFinished");
    assert_eq!(header.destination().unwrap().as_str(), primary.unique_name().unwrap().as_str());
    let body: (String, String, String) = message.body().deserialize().unwrap();
    assert_eq!(body, (result.clone(), final_state.0.clone(), final_state.2.clone()));

    // A bus ordering fence, from the same sender, avoids sleep-based checks:
    // neither a duplicate terminal nor a leaked broadcast may precede it.
    for peer in [&primary, &other] {
        _engine.emit_signal(Some(peer.unique_name().unwrap().as_str()), OBJECT_PATH,
            BUS_NAME, "QaBarrier", &()).await.unwrap();
    }
    let message = owner_signals.next().await.expect("owner barrier");
    assert_eq!(message.header().member().unwrap().as_str(), "QaBarrier");
    let message = other_signals.next().await.expect("other barrier");
    assert_eq!(message.header().member().unwrap().as_str(), "QaBarrier");

    // Successful plans are also single-use.
    assert!(start_write(
        &client, &id, &confirmation, true, true
    ).await.is_err());

    assert_eq!(launches(), baseline + 1);

    // Exercise real parser/controller outcomes through D-Bus, not synthetic state.
    for (offset, mode, status, code) in [
        (2, executor::FixtureEnding::Failure, "failed", "cleanup_failed"),
        (3, executor::FixtureEnding::MissingTerminal, "indeterminate", "outcome_unconfirmed"),
    ] {
        *ending.lock().unwrap() = mode;
        let (id, confirmation) = prepare_write(&client).await;
        let operation = start_write(&client, &id, &confirmation, true, true).await.unwrap();
        let permit = install_gate.clone().acquire_owned().await.unwrap();
        assert_eq!(*write_result.lock().unwrap(), Some(false));
        drop(permit);
        let (snapshot,): (operations::Snapshot,) = client.call("GetOperation", &(&operation,)).await.unwrap();
        assert_eq!((snapshot.0.as_str(), snapshot.2.as_str()), (status, code));
        assert_eq!(snapshot.1.len(), 7);
        for phase in &snapshot.1 {
            let message = owner_signals.next().await.unwrap();
            assert_eq!(message.header().member().unwrap().as_str(), "OperationPhase");
            assert_eq!(message.body().deserialize::<(String, String)>().unwrap(), (operation.clone(), phase.clone()));
        }
        let message = owner_signals.next().await.unwrap();
        assert_eq!(message.header().member().unwrap().as_str(), "OperationFinished");
        assert_eq!(message.body().deserialize::<(String, String, String)>().unwrap(),
            (operation.clone(), status.into(), code.into()));
        assert!(start_write(&client, &id, &confirmation, true, true).await.is_err());
        assert_eq!(launches(), baseline + offset);
    }

    // Disconnect after acceptance, while the worker still owns its permit.
    // Wait for NameOwnerChanged on a separate connection before allowing monitoring.
    *ending.lock().unwrap() = executor::FixtureEnding::Success;
    let (release, hold) = std::sync::mpsc::channel();
    *after_accept.lock().unwrap() = Some(hold);
    let bus = Proxy::new(&other, "org.freedesktop.DBus", "/org/freedesktop/DBus", "org.freedesktop.DBus").await.unwrap();
    let mut owners = bus.receive_signal("NameOwnerChanged").await.unwrap();
    let owner = primary.unique_name().unwrap().to_string();
    let (id, confirmation) = prepare_write(&client).await;
    let operation = start_write(&client, &id, &confirmation, true, true).await.unwrap();
    assert!(install_gate.clone().try_acquire_owned().is_err());
    assert_eq!(operations.lock().unwrap().get(&operation, &owner).unwrap().0, "running");
    drop(owner_signals);
    drop(client);
    primary.close().await.unwrap();
    loop {
        let message = owners.next().await.expect("missing owner disconnect");
        let (name, old, new): (String, String, String) = message.body().deserialize().unwrap();
        if name == owner && old == owner && new.is_empty() { break; }
    }
    release.send(()).unwrap();
    let permit = install_gate.clone().acquire_owned().await.unwrap();
    assert_eq!(*write_result.lock().unwrap(), Some(true));
    assert_eq!(operations.lock().unwrap().get(&operation, &owner).unwrap().0, "succeeded");
    assert_eq!(launches(), baseline + 4);
    drop(permit);
    // A new connection cannot impersonate the disconnected owner or retry its plan.
    let replacement = Connection::session().await.unwrap();
    let replacement = Proxy::new(&replacement, BUS_NAME, OBJECT_PATH, BUS_NAME).await.unwrap();
    assert!(replacement.call::<_, _, (operations::Snapshot,)>("GetOperation", &(&operation,)).await.is_err());
    assert!(start_write(&replacement, &id, &confirmation, true, true).await.is_err());
    assert_eq!(launches(), baseline + 4);
    // The service is gone: no successful status can be fabricated by the bus.
    _engine.close().await.unwrap();
    loop {
        let message = owners.next().await.expect("missing service disconnect");
        let (name, _, new): (String, String, String) = message.body().deserialize().unwrap();
        if name == BUS_NAME && new.is_empty() { break; }
    }
    assert!(replacement.call::<_, _, (operations::Snapshot,)>("GetOperation", &(&operation,)).await.is_err());
}

struct CredentialTransportProbe;

#[zbus::interface(name = "org.prataos.Installer1.CredentialTransportTest")]
impl CredentialTransportProbe {
    fn validate_credentials_fd(
        &self,
        fd: zbus::zvariant::OwnedFd,
    ) -> zbus::fdo::Result<&'static str> {
        use std::os::fd::{AsRawFd, OwnedFd};

        let fd: OwnedFd = fd.into();
        let raw = fd.as_raw_fd();

        let payload = crate::credential_payload::parse_sealed_memfd(&fd)
            .map_err(|_| zbus::fdo::Error::InvalidArgs(
                "Invalid credential descriptor".into()
            ))?;

        let flags = unsafe { libc::fcntl(raw, libc::F_GETFD) };

        if flags < 0 || flags & libc::FD_CLOEXEC == 0 {
            return Err(zbus::fdo::Error::Failed(
                "Descriptor close-on-exec verification failed".into()
            ));
        }

        if payload.user_password() != "qa-user"
            || payload.root_password() != "qa-root"
        {
            return Err(zbus::fdo::Error::InvalidArgs(
                "Unexpected credential fixture".into()
            ));
        }

        drop(fd);

        if !crate::executor::run_credential_transport_fixture(payload) {
            return Err(zbus::fdo::Error::Failed(
                "Credential pipe fixture failed".into()
            ));
        }

        Ok("accepted")
    }
}

fn credential_transport_fixture(sealed: bool) -> std::os::fd::OwnedFd {
    use std::ffi::CString;
    use std::os::fd::{FromRawFd, OwnedFd};

    let user = b"qa-user";
    let root = b"qa-root";

    let mut data = b"PRCR".to_vec();
    data.extend_from_slice(&1u16.to_le_bytes());
    data.extend_from_slice(&0u16.to_le_bytes());
    data.extend_from_slice(&(user.len() as u32).to_le_bytes());
    data.extend_from_slice(&(root.len() as u32).to_le_bytes());
    data.extend_from_slice(user);
    data.extend_from_slice(root);

    let name = CString::new("prata-dbus-qa").unwrap();

    let raw = unsafe {
        libc::memfd_create(
            name.as_ptr(),
            libc::MFD_CLOEXEC | libc::MFD_ALLOW_SEALING,
        )
    };

    assert!(raw >= 0);

    let fd = unsafe { OwnedFd::from_raw_fd(raw) };

    let mut offset = 0;

    while offset < data.len() {
        let written = unsafe {
            libc::write(
                raw,
                data[offset..].as_ptr().cast(),
                data.len() - offset,
            )
        };

        assert!(written > 0);
        offset += written as usize;
    }

    if sealed {
        let seals = libc::F_SEAL_WRITE
            | libc::F_SEAL_GROW
            | libc::F_SEAL_SHRINK
            | libc::F_SEAL_SEAL;

        assert_eq!(
            unsafe { libc::fcntl(raw, libc::F_ADD_SEALS, seals) },
            0
        );
    }

    fd
}

#[tokio::test]
#[ignore = "run with PRATA_TEST_PRIVATE_BUS=1 under dbus-run-session"]
async fn sealed_memfd_crosses_private_dbus_and_is_validated() {
    use zbus::Proxy;
    use zbus::connection::Builder;

    const NAME: &str = "org.prataos.Installer1.CredentialTransportTest";
    const PATH: &str = "/org/prataos/Installer1/CredentialTransportTest";
    const INTERFACE: &str = "org.prataos.Installer1.CredentialTransportTest";

    assert_eq!(
        std::env::var("PRATA_TEST_PRIVATE_BUS").as_deref(),
        Ok("1")
    );

    let _server = Builder::session()
        .unwrap()
        .name(NAME)
        .unwrap()
        .serve_at(PATH, CredentialTransportProbe)
        .unwrap()
        .build()
        .await
        .unwrap();

    let client = Connection::session().await.unwrap();

    let proxy = Proxy::new(&client, NAME, PATH, INTERFACE)
        .await
        .unwrap();

    // Valid sealed memfd crosses D-Bus and reaches the real PRCR parser.
    let valid: zbus::zvariant::OwnedFd =
        credential_transport_fixture(true).into();

    let result: String = proxy
        .call("ValidateCredentialsFd", &(valid,))
        .await
        .unwrap();

    assert_eq!(result, "accepted");

    // An unsealed memfd must be rejected.
    let invalid: zbus::zvariant::OwnedFd =
        credential_transport_fixture(false).into();

    let error = proxy
        .call::<_, _, String>("ValidateCredentialsFd", &(invalid,))
        .await
        .unwrap_err();

    assert!(
        error.to_string().contains("Invalid credential descriptor"),
        "Unexpected D-Bus error: {error}"
    );
}


#[tokio::test]
#[ignore = "requires Qt transport client and private D-Bus"]
async fn qt_memfd_crosses_dbus_into_rust() {
    assert_eq!(
        std::env::var("PRATA_TEST_PRIVATE_BUS").as_deref(),
        Ok("1")
    );

    let executable = std::env::var("PRATA_QT_CREDENTIAL_CLIENT")
        .expect("Qt credential transport client required");

    let _server = Builder::session()
        .unwrap()
        .name("org.prataos.Installer1.CredentialTransportTest")
        .unwrap()
        .serve_at(
            "/org/prataos/Installer1/CredentialTransportTest",
            CredentialTransportProbe,
        )
        .unwrap()
        .build()
        .await
        .unwrap();

    let output = tokio::task::spawn_blocking(move || {
        std::process::Command::new(executable)
            .output()
            .expect("Could not launch Qt fixture")
    })
    .await
    .unwrap();

    assert!(output.status.success(), "Qt fixture failed");
    assert_eq!(
        output.stdout,
        b"qt-rust-credential-transport-ok\n"
    );
    assert!(output.stderr.is_empty());
}

// QA-only contract: production XML and bus policy remain unchanged.
fn installer_method_signatures(xml: &str) -> std::collections::BTreeMap<String, (String, String)> {
    fn attr<'a>(tag: &'a str, name: &str) -> Option<&'a str> {
        let prefix = format!("{name}=");
        let value = tag.split_once(prefix.as_str())?.1;
        let quote = value.chars().next()?;
        if quote != '"' && quote != '\'' { return None; }
        value[1..].split_once(quote).map(|(value, _)| value)
    }
    let mut active = false;
    let mut method = None::<String>;
    let mut methods = std::collections::BTreeMap::<String, (String, String)>::new();
    for tag in xml.split('<').filter_map(|s| s.split_once('>').map(|(tag, _)| tag.trim())) {
        if tag.starts_with("interface ") {
            active = attr(tag, "name") == Some(BUS_NAME);
        } else if tag == "/interface" {
            active = false;
            method = None;
        } else if active && tag.starts_with("method ") {
            let name = attr(tag, "name").expect("method name").to_owned();
            assert!(methods.insert(name.clone(), (String::new(), String::new())).is_none());
            method = Some(name);
        } else if active && tag == "/method" {
            method = None;
        } else if active && tag.starts_with("arg ") {
            if let Some(name) = &method {
                let signature = attr(tag, "type").expect("argument type");
                let pair = methods.get_mut(name).unwrap();
                match attr(tag, "direction").unwrap_or("in") {
                    "in" => pair.0.push_str(signature),
                    "out" => pair.1.push_str(signature),
                    _ => panic!("unexpected argument direction"),
                }
            }
        }
    }
    methods
}

fn installer_signal_signatures(xml: &str) -> std::collections::BTreeMap<String, String> {
    fn attr<'a>(tag: &'a str, name: &str) -> Option<&'a str> {
        let prefix = format!("{name}=");
        let value = tag.split_once(prefix.as_str())?.1;
        let quote = value.chars().next()?;
        if quote != '\"' && quote != '\'' { return None; }
        value[1..].split_once(quote).map(|(value, _)| value)
    }
    let mut active = false;
    let mut signal = None::<String>;
    let mut signals = std::collections::BTreeMap::<String, String>::new();
    for tag in xml.split('<').filter_map(|s| s.split_once('>').map(|(tag, _)| tag.trim())) {
        if tag.starts_with("interface ") {
            active = attr(tag, "name") == Some(BUS_NAME);
        } else if tag == "/interface" {
            active = false;
            signal = None;
        } else if active && tag.starts_with("signal ") {
            let name = attr(tag, "name").expect("signal name").to_owned();
            assert!(signals.insert(name.clone(), String::new()).is_none());
            signal = Some(name);
        } else if active && tag == "/signal" {
            signal = None;
        } else if active && tag.starts_with("arg ") {
            if let Some(name) = &signal {
                signals.get_mut(name).unwrap().push_str(attr(tag, "type").expect("signal argument type"));
            }
        }
    }
    signals
}

#[tokio::test]
#[ignore = "run with PRATA_TEST_PRIVATE_BUS=1 under dbus-run-session"]
async fn private_contract_matches_xml_and_session_denies_write() {
    assert_eq!(std::env::var("PRATA_TEST_PRIVATE_BUS").as_deref(), Ok("1"));
    // No mocked system mode, no Polkit authority, no real inventory/preflight.
    let _engine = Builder::session().unwrap().name(BUS_NAME).unwrap()
        .serve_at(OBJECT_PATH, Installer::new(false)).unwrap().build().await.unwrap();
    let connection = Connection::session().await.unwrap();
    let introspect = Proxy::new(&connection, BUS_NAME, OBJECT_PATH,
        "org.freedesktop.DBus.Introspectable").await.unwrap();
    let xml: String = introspect.call("Introspect", &()).await.unwrap();
    let actual = installer_method_signatures(&xml);
    let qa = installer_method_signatures(include_str!("../tests/fixtures/Installer1.qa.xml"));
    let production = installer_method_signatures(include_str!("../../interfaces/dbus/org.prataos.Installer1.xml"));
    assert_eq!(actual, qa);
    let actual_signals = installer_signal_signatures(&xml);
    let qa_signals = installer_signal_signatures(include_str!("../tests/fixtures/Installer1.qa.xml"));
    assert_eq!(actual_signals, qa_signals);
    assert_eq!(qa_signals, std::collections::BTreeMap::from([
        ("OperationPhase".to_owned(), "ss".to_owned()),
        ("OperationFinished".to_owned(), "sss".to_owned()),
    ]));
    assert_eq!(installer_signal_signatures(include_str!("../../interfaces/dbus/org.prataos.Installer1.xml")), qa_signals);
    assert_eq!(qa.len(), 6);
    assert_eq!(qa.get("GetOperation"), Some(&("s".to_owned(), "(sass)".to_owned())));
    assert_eq!(production, qa);
    for (name, signature) in &production {
        assert_eq!(qa.get(name), Some(signature));
    }
    assert_eq!(qa.get("PrepareInstall"), Some(&("stssss".to_owned(), "(ssstutass)".to_owned())));
    assert_eq!(qa.get("StartInstall"), Some(&("ssbh".to_owned(), "s".to_owned())));
    let proxy = Proxy::new(&connection, BUS_NAME, OBJECT_PATH, BUS_NAME).await.unwrap();
    let error = proxy.call::<_, _, (operations::Snapshot,)>("GetOperation", &("unknown",)).await.unwrap_err();
    assert!(error.to_string().contains("Installation requires the system bus"));
    type Review = (String, String, String, u64, u32, u64, Vec<String>, String);
    let baseline = executor::WRITE_FIXTURE_CALLS.load(Ordering::SeqCst);
    let err = proxy.call::<_, _, (Review,)>("PrepareInstall", &(DEVICE, SIZE, "prata-qa", "prataqa", "Prata QA", "us-intl"))
        .await.unwrap_err();
    assert!(err.to_string().contains("Installation requires the system bus"));
    let fd: zbus::zvariant::OwnedFd = credential_transport_fixture(true).into();
    let err = proxy.call::<_, _, String>("StartInstall", &(
        "invalid-plan", "FORMATAR fixture", true, fd
    )).await.unwrap_err();
    assert!(err.to_string().contains("Installation requires the system bus"));
    assert_eq!(executor::WRITE_FIXTURE_CALLS.load(Ordering::SeqCst), baseline);
}
