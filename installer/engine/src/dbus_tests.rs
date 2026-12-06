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

fn preflight_fixture(target: &Target) -> inventory::ReadResult<()> {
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
    Ok(())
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
            .contains("Could not verify the signed Core preflight")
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
}
