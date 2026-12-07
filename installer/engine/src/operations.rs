//! Bounded, owner-scoped QA operation snapshots. No secrets or raw executor output.
use crate::executor_events::{ErrorCode, Outcome, Phase};
use std::collections::VecDeque;

const MAX_OPERATIONS: usize = 64;
const PHASES: [Phase; 7] = [Phase::Validate, Phase::VerifyMedia, Phase::Storage,
    Phase::Deploy, Phase::Configure, Phase::Boot, Phase::Finalize];

pub(super) type Snapshot = (String, Vec<String>, String);

struct Operation {
    id: String,
    owner: String,
    phases: Vec<Phase>,
    outcome: Option<Outcome>,
}

#[derive(Default)]
pub(super) struct Operations {
    entries: VecDeque<Operation>,
}

impl Operations {
    // Called only after process creation and credential handoff are accepted.
    pub(super) fn begin(&mut self, id: &str, owner: &str) -> bool {
        if self.entries.iter().any(|entry| entry.id == id || entry.outcome.is_none()) {
            return false;
        }
        if self.entries.len() == MAX_OPERATIONS {
            self.entries.pop_front();
        }
        self.entries.push_back(Operation { id: id.into(), owner: owner.into(),
            phases: Vec::new(), outcome: None });
        true
    }

    // Return true only when a new, ordered phase was recorded.
    pub(super) fn phase(&mut self, id: &str, phase: Phase) -> bool {
        if let Some(entry) = self.entries.iter_mut().find(|entry| entry.id == id) {
            if entry.outcome.is_none() && PHASES.get(entry.phases.len()) == Some(&phase) {
                entry.phases.push(phase);
                return true;
            }
        }
        false
    }

    // Only the controller's resolved outcome may finalize an accepted operation.
    // A successful exit without all seven phases cannot become success.
    pub(super) fn finish(&mut self, id: &str, outcome: Outcome) -> bool {
        let Some(entry) = self.entries.iter_mut().find(|entry| entry.id == id) else {
            return false;
        };
        if entry.outcome.is_some() { return false; }
        let outcome = match outcome {
            Outcome::Succeeded if entry.phases.len() != PHASES.len() => Outcome::Indeterminate,
            Outcome::Failed(phase, _) if entry.phases.last() != Some(&phase) => Outcome::Indeterminate,
            outcome => outcome,
        };
        entry.outcome = Some(outcome);
        true
    }

    pub(super) fn get(&self, id: &str, owner: &str) -> Option<Snapshot> {
        let entry = self.entries.iter().find(|entry| entry.id == id && entry.owner == owner)?;
        let (status, code) = match &entry.outcome {
            None => ("running", "-"),
            Some(Outcome::Succeeded) => ("succeeded", "-"),
            Some(Outcome::Failed(_, code)) => ("failed", error_name(*code)),
            Some(Outcome::Indeterminate) => ("indeterminate", "outcome_unconfirmed"),
        };
        Some((status.into(), entry.phases.iter().map(|phase| phase_name(*phase).into()).collect(), code.into()))
    }
}

pub(super) fn phase_name(phase: Phase) -> &'static str {
    match phase {
        Phase::Validate => "validate", Phase::VerifyMedia => "verify_media",
        Phase::Storage => "storage", Phase::Deploy => "deploy", Phase::Configure => "configure",
        Phase::Boot => "boot", Phase::Finalize => "finalize",
    }
}

fn error_name(code: ErrorCode) -> &'static str {
    match code {
        ErrorCode::UnsupportedEnvironment => "unsupported_environment",
        ErrorCode::InvalidPlan => "invalid_plan", ErrorCode::MediaUnavailable => "media_unavailable",
        ErrorCode::LockFailed => "lock_failed", ErrorCode::StorageBusy => "storage_busy",
        ErrorCode::PayloadInvalid => "payload_invalid", ErrorCode::StorageFailed => "storage_failed",
        ErrorCode::DeployFailed => "deploy_failed", ErrorCode::ConfigurationFailed => "configuration_failed",
        ErrorCode::BootFailed => "boot_failed", ErrorCode::VerificationFailed => "verification_failed",
        ErrorCode::Interrupted => "interrupted", ErrorCode::CleanupFailed => "cleanup_failed",
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn owner_scoped_history_and_single_terminal() {
        let mut store = Operations::default();
        assert!(store.begin("one", ":1.1"));
        assert!(!store.begin("two", ":1.2"));
        assert!(store.get("one", ":1.2").is_none());
        assert!(store.get("missing", ":1.1").is_none());
        assert_eq!(store.get("one", ":1.1").unwrap().0, "running");
        store.phase("one", Phase::Boot); // not a valid next phase
        for phase in PHASES { store.phase("one", phase); }
        assert!(store.finish("one", Outcome::Succeeded));
        assert!(!store.finish("one", Outcome::Indeterminate));
        store.phase("one", Phase::Finalize);
        let (status, phases, code) = store.get("one", ":1.1").unwrap();
        assert_eq!(status, "succeeded");
        assert_eq!(phases, PHASES.map(phase_name).to_vec());
        assert_eq!(code, "-");
    }

    #[test]
    fn only_new_ordered_phases_are_publishable() {
        let mut store = Operations::default();
        assert!(!store.phase("missing", Phase::Validate));
        assert!(store.begin("one", ":1.1"));
        assert!(!store.phase("one", Phase::Storage));
        assert!(store.phase("one", Phase::Validate));
        assert!(!store.phase("one", Phase::Validate));
        assert!(store.phase("one", Phase::VerifyMedia));
        assert!(store.finish("one", Outcome::Indeterminate));
        assert!(!store.phase("one", Phase::Storage));
        assert!(!store.finish("one", Outcome::Indeterminate));
    }

    #[test]
    fn failed_and_indeterminate_are_distinct() {
        let mut store = Operations::default();
        assert!(store.begin("one", ":1.1"));
        store.phase("one", Phase::Validate);
        assert!(store.finish("one", Outcome::Failed(Phase::Validate, ErrorCode::InvalidPlan)));
        let (status, phases, code) = store.get("one", ":1.1").unwrap();
        assert_eq!((status.as_str(), code.as_str()), ("failed", "invalid_plan"));
        assert_eq!(phases, vec!["validate"]);
        assert!(store.begin("two", ":1.1"));
        assert!(store.finish("two", Outcome::Succeeded));
        assert_eq!(store.get("two", ":1.1").unwrap().0, "indeterminate");
    }

    #[test]
    fn bounded_history_never_evicts_active_operation() {
        let mut store = Operations::default();
        for n in 0..MAX_OPERATIONS {
            let id = n.to_string();
            assert!(store.begin(&id, ":1.1"));
            assert!(store.finish(&id, Outcome::Indeterminate));
        }
        assert!(store.begin("active", ":1.2"));
        assert_eq!(store.entries.len(), MAX_OPERATIONS);
        assert!(store.get("0", ":1.1").is_none());
        assert!(!store.begin("other", ":1.1"));
        assert_eq!(store.get("active", ":1.2").unwrap().0, "running");
    }
}
