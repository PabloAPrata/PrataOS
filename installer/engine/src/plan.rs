use crate::authorization::Action;
use serde::Serialize;
use std::collections::HashMap;
use std::time::{Duration, Instant};
use zbus::zvariant::Type;

const PLAN_TTL: Duration = Duration::from_secs(120);
const MAX_PLANS: usize = 64;

#[derive(Clone, Debug, Eq, PartialEq)]
pub struct Target {
    pub device_id: String,
    pub kernel_path: String,
    pub model: String,
    pub size_bytes: u64,
    pub disk_sequence: u64,
}

#[derive(Serialize, Type)]
pub struct Review {
    plan_id: String,
    device_id: String,
    model: String,
    size_bytes: u64,
    expires_in_seconds: u32,
    esp_bytes: u64,
    layout: Vec<&'static str>,
    confirmation: String,
}

/// Non-secret account data, immutable once the write plan is prepared.
#[derive(Clone, Debug, Eq, PartialEq)]
pub struct InstallOptions {
    pub hostname: String,
    pub user: String,
    pub full_name: String,
    pub keyboard: String,
}

impl InstallOptions {
    #[cfg(test)]
    pub fn new(hostname: String, user: String) -> Option<Self> {
        Self::with_profile(hostname, user.clone(), user, "us".into())
    }

    pub fn with_profile(hostname: String, user: String, full_name: String, keyboard: String) -> Option<Self> {
        let h = hostname.as_bytes();
        let u = user.as_bytes();
        let valid = (1..=63).contains(&h.len())
            && h.first().is_some_and(u8::is_ascii_alphanumeric)
            && h.last().is_some_and(u8::is_ascii_alphanumeric)
            && h.iter().all(|b| b.is_ascii_alphanumeric() || *b == b'-')
            && (1..=31).contains(&u.len())
            && user != "root"
            && u.first().is_some_and(|b| b.is_ascii_lowercase() || *b == b'_')
            && u.iter().all(|b| b.is_ascii_lowercase() || b.is_ascii_digit() || matches!(*b, b'_' | b'-'));
        (valid && valid_profile(&full_name, &keyboard)).then_some(Self { hostname, user, full_name, keyboard })
    }
}

pub(crate) fn valid_profile(name: &str, keyboard: &str) -> bool {
    !name.is_empty() && name.chars().count() <= 60 && name.len() <= 240
        && name.trim() == name
        && !name.chars().any(|c| c.is_control() || matches!(c, ':' | ','))
        && matches!(keyboard, "br" | "us" | "us-intl")
}

#[derive(Clone, Debug, Eq, PartialEq)]
pub struct Plan {
    id: String,
    expires: Instant,
    pub target: Target,
    claimed: bool,
    action: Action,
    install_options: Option<InstallOptions>,
}

impl Plan {
    pub fn install_options(&self) -> Option<&InstallOptions> {
        self.install_options.as_ref()
    }

    // A claimed production plan is protected by the exclusive install gate
    // and a request-scoped cleanup guard. Its review TTL is no longer relevant.
    fn active_install(&self) -> bool {
        self.claimed && self.action == Action::Write && self.install_options.is_some()
    }

    pub fn action(&self) -> Action {
        self.action
    }

    fn confirmation(&self) -> String {
        let verb = match self.action {
            Action::Simulate => "SIMULAR",
            Action::Write => "FORMATAR",
        };
        format!(
            "{} {} {}",
            verb, self.target.device_id, self.target.size_bytes
        )
    }
}

#[derive(Debug, Eq, PartialEq)]
pub enum PlanError {
    Capacity,
    Unavailable,
    IncorrectConfirmation,
    TargetChanged,
}

#[derive(Default)]
pub struct Plans {
    by_caller: HashMap<String, Plan>,
}

impl Plans {
    pub fn prepare(
        &mut self,
        caller: &str,
        id: String,
        target: Target,
        action: Action,
        now: Instant,
    ) -> Result<Review, PlanError> {
        self.prepare_inner(caller, id, target, action, None, now)
    }

    pub fn prepare_install(
        &mut self,
        caller: &str,
        id: String,
        target: Target,
        options: InstallOptions,
        now: Instant,
    ) -> Result<Review, PlanError> {
        self.prepare_inner(caller, id, target, Action::Write, Some(options), now)
    }

    fn prepare_inner(
        &mut self,
        caller: &str,
        id: String,
        target: Target,
        action: Action,
        install_options: Option<InstallOptions>,
        now: Instant,
    ) -> Result<Review, PlanError> {
        self.by_caller.retain(|_, plan| plan.expires > now || plan.active_install());
        if !self.by_caller.contains_key(caller) && self.by_caller.len() >= MAX_PLANS {
            return Err(PlanError::Capacity);
        }
        let plan = Plan {
            id,
            expires: now + PLAN_TTL,
            target,
            claimed: false,
            action,
            install_options,
        };
        let review = Review {
            plan_id: plan.id.clone(),
            device_id: plan.target.device_id.clone(),
            model: plan.target.model.clone(),
            size_bytes: plan.target.size_bytes,
            expires_in_seconds: PLAN_TTL.as_secs() as u32,
            esp_bytes: 2 * 1024 * 1024 * 1024,
            layout: vec![
                "gpt",
                "fat32",
                "btrfs",
                "@root",
                "@home",
                "@games",
                "@ai",
                "@render",
                "@cache",
                "@snapshots",
                "@swap",
            ],
            confirmation: plan.confirmation(),
        };
        self.by_caller.insert(caller.to_owned(), plan);
        Ok(review)
    }

    pub fn claim(
        &mut self,
        caller: &str,
        id: &str,
        confirmation: &str,
        action: Action,
        now: Instant,
    ) -> Result<Plan, PlanError> {
        let plan = self
            .by_caller
            .get_mut(caller)
            .ok_or(PlanError::Unavailable)?;
        if plan.id != id || plan.action != action || plan.claimed {
            return Err(PlanError::Unavailable);
        }
        if plan.expires <= now {
            eprintln!("prata-engine: review expired before claim");
            return Err(PlanError::Unavailable);
        }
        if plan.confirmation() != confirmation {
            return Err(PlanError::IncorrectConfirmation);
        }
        plan.claimed = true;
        Ok(plan.clone())
    }

    // Remove only the exact claimed plan, never its replacement.
    pub fn release_claim(&mut self, caller: &str, claimed: &Plan) {
        if self.by_caller.get(caller).is_some_and(|plan| plan == claimed && plan.claimed) {
            self.by_caller.remove(caller);
        }
    }

    pub fn complete(
        &mut self,
        caller: &str,
        claimed: &Plan,
        current: &Target,
        now: Instant,
    ) -> Result<(), PlanError> {
        if self
            .by_caller
            .get(caller)
            .is_none_or(|plan| plan != claimed || !plan.claimed
                || (!plan.active_install() && plan.expires <= now))
        {
            return Err(PlanError::Unavailable);
        }
        self.by_caller.remove(caller);
        if &claimed.target != current {
            return Err(PlanError::TargetChanged);
        }
        Ok(())
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    pub fn target() -> Target {
        Target {
            device_id: "wwn-prata".into(),
            kernel_path: "/dev/sda".into(),
            model: "Test fixture".into(),
            size_bytes: 9_000_000_000,
            disk_sequence: 42,
        }
    }

    #[test]
    fn write_options_are_validated_and_bound_to_the_plan() {
        let opts = InstallOptions::with_profile("prata".into(), "pablo".into(), "Pablo Prata".into(), "us-intl".into()).unwrap();
        assert_eq!(opts.full_name, "Pablo Prata");
        assert_eq!(opts.keyboard, "us-intl");
        for name in ["", "  ", " Pablo", "Pablo:", "Pablo,Prata", "Pablo\nPrata"] {
            assert!(!valid_profile(name, "us"));
        }
        assert!(valid_profile("João Prata", "br"));
        assert!(!valid_profile("Pablo Prata", "other"));
        for (host, user) in [("-bad", "qa"), ("good", "root"), ("good", "UPPER"), ("good", "a:b"), ("", "qa")] {
            assert!(InstallOptions::new(host.into(), user.into()).is_none());
        }
        let options = InstallOptions::new("prata-qa".into(), "prataqa".into()).unwrap();
        let now = Instant::now();
        let disk = target();
        let mut plans = Plans::default();
        let review = plans.prepare_install(":1.1", "write".into(), disk.clone(), options.clone(), now).unwrap();
        let claimed = plans.claim(":1.1", "write", &review.confirmation, Action::Write, now).unwrap();
        assert_eq!(claimed.install_options(), Some(&options));
        let changed = InstallOptions::new("other-host".into(), "otheruser".into()).unwrap();
        plans.prepare_install(":1.1", "next".into(), disk.clone(), changed, now).unwrap();
        assert_eq!(plans.complete(":1.1", &claimed, &disk, now), Err(PlanError::Unavailable));
        assert_eq!(claimed.install_options(), Some(&options));
    }

    #[test]
    fn claimed_install_survives_review_ttl_but_is_single_use() {
        let mut plans = Plans::default();
        let now = Instant::now();
        let later = now + PLAN_TTL + Duration::from_secs(30);
        let disk = target();
        let options = InstallOptions::new("prata-qa".into(), "prataqa".into()).unwrap();
        let review = plans.prepare_install(":1.1", "write".into(), disk.clone(), options.clone(), now).unwrap();
        let claimed = plans.claim(":1.1", "write", &review.confirmation, Action::Write, now).unwrap();
        // Preparing an unrelated plan must not evict an authorized in-flight plan.
        plans.prepare(":1.2", "other".into(), disk.clone(), Action::Simulate, later).unwrap();
        assert_eq!(plans.complete(":1.1", &claimed, &disk, later), Ok(()));
        assert_eq!(plans.complete(":1.1", &claimed, &disk, later), Err(PlanError::Unavailable));
        let review = plans.prepare_install(":1.1", "expired".into(), disk.clone(), options.clone(), now).unwrap();
        assert_eq!(plans.claim(":1.1", "expired", &review.confirmation, Action::Write, later), Err(PlanError::Unavailable));
        let review = plans.prepare_install(":1.1", "changed".into(), disk.clone(), options.clone(), later).unwrap();
        let claimed = plans.claim(":1.1", "changed", &review.confirmation, Action::Write, later).unwrap();
        let mut changed = disk.clone();
        changed.disk_sequence += 1;
        assert_eq!(plans.complete(":1.1", &claimed, &changed, later + PLAN_TTL), Err(PlanError::TargetChanged));
        let review = plans.prepare_install(":1.1", "cancelled".into(), disk.clone(), options.clone(), later).unwrap();
        let claimed = plans.claim(":1.1", "cancelled", &review.confirmation, Action::Write, later).unwrap();
        plans.release_claim(":1.1", &claimed);
        assert_eq!(plans.complete(":1.1", &claimed, &disk, later), Err(PlanError::Unavailable));
        let review = plans.prepare_install(":1.1", "old".into(), disk.clone(), options.clone(), later).unwrap();
        let old = plans.claim(":1.1", "old", &review.confirmation, Action::Write, later).unwrap();
        let review = plans.prepare_install(":1.1", "new".into(), disk.clone(), options, later).unwrap();
        plans.release_claim(":1.1", &old);
        assert!(plans.claim(":1.1", "new", &review.confirmation, Action::Write, later).is_ok());
    }

    #[test]
    fn confirmation_is_bound_to_the_caller_and_is_single_use() {
        let mut plans = Plans::default();
        let now = Instant::now();
        let target = target();
        let review = plans
            .prepare(":1.1", "test-id".into(), target.clone(), Action::Simulate, now)
            .unwrap();
        assert_eq!(
            plans
                .claim(":1.2", "test-id", &review.confirmation, Action::Simulate, now)
                .err(),
            Some(PlanError::Unavailable)
        );
        assert_eq!(
            plans
                .claim(":1.1", "test-id", "SIMULAR OUTRO", Action::Simulate, now)
                .err(),
            Some(PlanError::IncorrectConfirmation)
        );
        let claimed = plans
            .claim(":1.1", "test-id", &review.confirmation, Action::Simulate, now)
            .unwrap();
        assert_eq!(
            plans
                .claim(":1.1", "test-id", &review.confirmation, Action::Simulate, now)
                .err(),
            Some(PlanError::Unavailable)
        );
        assert_eq!(plans.complete(":1.1", &claimed, &target, now), Ok(()));
        assert_eq!(
            plans.complete(":1.1", &claimed, &target, now),
            Err(PlanError::Unavailable)
        );
    }

    #[test]
    fn pending_authorization_cannot_survive_replacement_or_expiry() {
        let mut plans = Plans::default();
        let now = Instant::now();
        let target = target();
        let review = plans
            .prepare(":1.1", "before".into(), target.clone(), Action::Simulate, now)
            .unwrap();
        let claimed = plans
            .claim(":1.1", "before", &review.confirmation, Action::Simulate, now)
            .unwrap();
        let replaced = plans
            .prepare(":1.1", "after".into(), target.clone(), Action::Simulate, now)
            .unwrap();
        assert_eq!(
            plans.complete(":1.1", &claimed, &target, now),
            Err(PlanError::Unavailable)
        );
        let claimed = plans
            .claim(":1.1", "after", &replaced.confirmation, Action::Simulate, now)
            .unwrap();
        assert_eq!(
            plans.complete(":1.1", &claimed, &target, now + PLAN_TTL),
            Err(PlanError::Unavailable)
        );
    }

    #[test]
    fn same_persistent_name_with_a_new_disk_sequence_cannot_be_reused() {
        let mut plans = Plans::default();
        let now = Instant::now();
        let mut target = target();
        let review = plans
            .prepare(":1.1", "test-id".into(), target.clone(), Action::Simulate, now)
            .unwrap();
        let claimed = plans
            .claim(":1.1", "test-id", &review.confirmation, Action::Simulate, now)
            .unwrap();
        target.disk_sequence += 1;
        assert_eq!(
            plans.complete(":1.1", &claimed, &target, now),
            Err(PlanError::TargetChanged)
        );
        assert_eq!(
            plans.complete(":1.1", &claimed, &target, now),
            Err(PlanError::Unavailable)
        );
    }

    #[test]
    fn plans_cannot_cross_the_simulation_and_write_boundary() {
        let mut plans = Plans::default();
        let now = Instant::now();
        let target = target();
        for (action, other, verb, other_verb) in [
            (Action::Simulate, Action::Write, "SIMULAR", "FORMATAR"),
            (Action::Write, Action::Simulate, "FORMATAR", "SIMULAR"),
        ] {
            let review = plans
                .prepare(":1.1", "purpose".into(), target.clone(), action, now)
                .unwrap();
            assert_eq!(
                review.confirmation,
                format!("{verb} wwn-prata 9000000000")
            );
            assert_eq!(
                plans
                    .claim(":1.1", "purpose", &review.confirmation, other, now)
                    .err(),
                Some(PlanError::Unavailable)
            );
            let wrong = format!("{other_verb} wwn-prata 9000000000");
            assert_eq!(
                plans.claim(":1.1", "purpose", &wrong, action, now).err(),
                Some(PlanError::IncorrectConfirmation)
            );
            let claimed = plans
                .claim(":1.1", "purpose", &review.confirmation, action, now)
                .unwrap();
            assert_eq!(claimed.action(), action);
            assert_eq!(plans.complete(":1.1", &claimed, &target, now), Ok(()));
        }
    }

    #[test]
    fn write_claim_rejects_another_caller_expiry_and_changed_target() {
        let now = Instant::now();
        let mut plans = Plans::default();
        let target = target();
        let review = plans
            .prepare(":1.1", "write".into(), target.clone(), Action::Write, now)
            .unwrap();
        assert_eq!(
            plans
                .claim(":1.2", "write", &review.confirmation, Action::Write, now)
                .err(),
            Some(PlanError::Unavailable)
        );
        let claimed = plans
            .claim(":1.1", "write", &review.confirmation, Action::Write, now)
            .unwrap();
        assert_eq!(
            plans
                .claim(":1.1", "write", &review.confirmation, Action::Write, now)
                .err(),
            Some(PlanError::Unavailable)
        );
        assert_eq!(
            plans.complete(":1.1", &claimed, &target, now + PLAN_TTL),
            Err(PlanError::Unavailable)
        );
        for (i, changed) in [
            Target {
                disk_sequence: target.disk_sequence + 1,
                ..target.clone()
            },
            Target {
                size_bytes: target.size_bytes + 1,
                ..target.clone()
            },
            Target {
                device_id: "wwn-other".into(),
                ..target.clone()
            },
            Target {
                kernel_path: "/dev/sdb".into(),
                ..target.clone()
            },
        ]
        .into_iter()
        .enumerate()
        {
            let id = format!("write-{i}");
            let review = plans
                .prepare(":1.1", id.clone(), target.clone(), Action::Write, now)
                .unwrap();
            let claimed = plans
                .claim(":1.1", &id, &review.confirmation, Action::Write, now)
                .unwrap();
            assert_eq!(
                plans.complete(":1.1", &claimed, &changed, now),
                Err(PlanError::TargetChanged)
            );
            assert_eq!(
                plans.complete(":1.1", &claimed, &target, now),
                Err(PlanError::Unavailable)
            );
        }
    }
}
