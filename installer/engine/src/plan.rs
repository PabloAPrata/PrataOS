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

#[derive(Clone)]
pub struct Plan {
    id: String,
    expires: Instant,
    pub target: Target,
    claimed: bool,
}

impl Plan {
    fn confirmation(&self) -> String {
        format!(
            "SIMULAR {} {}",
            self.target.device_id, self.target.size_bytes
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
        now: Instant,
    ) -> Result<Review, PlanError> {
        self.by_caller.retain(|_, plan| plan.expires > now);
        if !self.by_caller.contains_key(caller) && self.by_caller.len() >= MAX_PLANS {
            return Err(PlanError::Capacity);
        }
        let plan = Plan {
            id,
            expires: now + PLAN_TTL,
            target,
            claimed: false,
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
        now: Instant,
    ) -> Result<Plan, PlanError> {
        let plan = self
            .by_caller
            .get_mut(caller)
            .ok_or(PlanError::Unavailable)?;
        if plan.id != id || plan.claimed || plan.expires <= now {
            return Err(PlanError::Unavailable);
        }
        if plan.confirmation() != confirmation {
            return Err(PlanError::IncorrectConfirmation);
        }
        plan.claimed = true;
        Ok(plan.clone())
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
            .is_none_or(|plan| plan.id != claimed.id || !plan.claimed || plan.expires <= now)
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
    fn confirmation_is_bound_to_the_caller_and_is_single_use() {
        let mut plans = Plans::default();
        let now = Instant::now();
        let target = target();
        let review = plans
            .prepare(":1.1", "test-id".into(), target.clone(), now)
            .unwrap();
        assert_eq!(
            plans
                .claim(":1.2", "test-id", &review.confirmation, now)
                .err(),
            Some(PlanError::Unavailable)
        );
        assert_eq!(
            plans.claim(":1.1", "test-id", "SIMULAR OUTRO", now).err(),
            Some(PlanError::IncorrectConfirmation)
        );
        let claimed = plans
            .claim(":1.1", "test-id", &review.confirmation, now)
            .unwrap();
        assert_eq!(
            plans
                .claim(":1.1", "test-id", &review.confirmation, now)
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
            .prepare(":1.1", "before".into(), target.clone(), now)
            .unwrap();
        let claimed = plans
            .claim(":1.1", "before", &review.confirmation, now)
            .unwrap();
        let replaced = plans
            .prepare(":1.1", "after".into(), target.clone(), now)
            .unwrap();
        assert_eq!(
            plans.complete(":1.1", &claimed, &target, now),
            Err(PlanError::Unavailable)
        );
        let claimed = plans
            .claim(":1.1", "after", &replaced.confirmation, now)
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
            .prepare(":1.1", "test-id".into(), target.clone(), now)
            .unwrap();
        let claimed = plans
            .claim(":1.1", "test-id", &review.confirmation, now)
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
}
