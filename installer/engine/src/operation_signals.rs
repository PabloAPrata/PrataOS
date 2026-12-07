//! QA-only directed operation notifications. State snapshots remain authoritative.
use crate::{BUS_NAME, OBJECT_PATH};
use zbus::Connection;

pub(super) enum Notification {
    Phase(&'static str),
    Finished(String, String),
}

// Exactly seven phases and at most one terminal result per accepted operation.
// The blocking executor never waits for the bus or a client to read its signals.
pub(super) fn channel(
    connection: Connection,
    owner: String,
    operation_id: String,
) -> tokio::sync::mpsc::Sender<Notification> {
    let (tx, mut rx) = tokio::sync::mpsc::channel(8);
    tokio::spawn(async move {
        while let Some(event) = rx.recv().await {
            let result = match event {
                Notification::Phase(phase) => connection.emit_signal(
                    Some(owner.as_str()), OBJECT_PATH, BUS_NAME, "OperationPhase",
                    &(operation_id.as_str(), phase),
                ).await,
                Notification::Finished(status, code) => connection.emit_signal(
                    Some(owner.as_str()), OBJECT_PATH, BUS_NAME, "OperationFinished",
                    &(operation_id.as_str(), status.as_str(), code.as_str()),
                ).await,
            };
            if result.is_err() {
                // A lost bus/client cannot alter the resolved execution outcome.
                eprintln!("prata QA: operation notification unavailable");
                break;
            }
        }
    });
    tx
}

pub(super) fn publish(tx: &tokio::sync::mpsc::Sender<Notification>, event: Notification) {
    if tx.try_send(event).is_err() {
        eprintln!("prata QA: operation notification not queued");
    }
}

#[test]
fn notification_loss_does_not_change_authoritative_outcome() {
    use crate::{executor_events::{Outcome, Phase}, operations::Operations};
    let (tx, rx) = tokio::sync::mpsc::channel(8);
    drop(rx);
    let mut store = Operations::default();
    assert!(store.begin("operation", ":1.1"));
    for phase in [Phase::Validate, Phase::VerifyMedia, Phase::Storage, Phase::Deploy,
        Phase::Configure, Phase::Boot, Phase::Finalize] {
        assert!(store.phase("operation", phase));
        publish(&tx, Notification::Phase(crate::operations::phase_name(phase)));
    }
    assert!(store.finish("operation", Outcome::Succeeded));
    let (status, phases, code) = store.get("operation", ":1.1").unwrap();
    publish(&tx, Notification::Finished(status.clone(), code.clone()));
    assert_eq!(store.get("operation", ":1.1"), Some((status, phases, code)));
    assert!(!store.finish("operation", Outcome::Indeterminate));
}
