use std::io::{self, BufRead, Read};
use std::process::ExitStatus;

const VERSION: &str = "PRATA_EXECUTOR_V1";
const MAX_RECORD_BYTES: u64 = 64;

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub(super) enum Phase {
    Validate,
    VerifyMedia,
    Storage,
    Deploy,
    Configure,
    Boot,
    Finalize,
}

const PHASES: &[(&str, Phase)] = &[
    ("validate", Phase::Validate),
    ("verify_media", Phase::VerifyMedia),
    ("storage", Phase::Storage),
    ("deploy", Phase::Deploy),
    ("configure", Phase::Configure),
    ("boot", Phase::Boot),
    ("finalize", Phase::Finalize),
];

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub(super) enum ErrorCode {
    UnsupportedEnvironment,
    InvalidPlan,
    MediaUnavailable,
    LockFailed,
    StorageBusy,
    PayloadInvalid,
    StorageFailed,
    DeployFailed,
    ConfigurationFailed,
    BootFailed,
    VerificationFailed,
    Interrupted,
    CleanupFailed,
}

impl ErrorCode {
    fn parse(phase: Phase, code: &str) -> Option<Self> {
        Some(match (phase, code) {
            (Phase::Validate, "unsupported_environment") => Self::UnsupportedEnvironment,
            (Phase::Validate, "invalid_plan") => Self::InvalidPlan,
            (Phase::Validate, "media_unavailable") => Self::MediaUnavailable,
            (Phase::Validate, "lock_failed") => Self::LockFailed,
            (Phase::Validate, "storage_busy") => Self::StorageBusy,
            (Phase::VerifyMedia, "payload_invalid") => Self::PayloadInvalid,
            (Phase::Storage, "storage_failed") => Self::StorageFailed,
            (Phase::Deploy, "deploy_failed") => Self::DeployFailed,
            (Phase::Configure, "configuration_failed") => Self::ConfigurationFailed,
            (Phase::Boot, "boot_failed") => Self::BootFailed,
            (Phase::Finalize, "verification_failed") => Self::VerificationFailed,
            (_, "interrupted") => Self::Interrupted,
            (
                Phase::Storage | Phase::Deploy | Phase::Configure | Phase::Boot | Phase::Finalize,
                "cleanup_failed",
            ) => Self::CleanupFailed,
            _ => return None,
        })
    }
}

#[derive(Debug, PartialEq, Eq)]
pub(super) enum ProtocolError {
    Read(io::ErrorKind),
    UnsupportedVersion,
    InvalidRecord,
    UnexpectedEvent,
}

#[derive(Debug, PartialEq, Eq)]
pub(super) enum Terminal {
    Done,
    Error(Phase, ErrorCode),
}

#[derive(Debug, PartialEq, Eq)]
pub(super) enum Outcome {
    Succeeded,
    Failed(Phase, ErrorCode),
    Indeterminate,
}

pub(super) fn read_events(
    mut stdout: impl BufRead,
    mut on_phase: impl FnMut(Phase),
) -> Result<Option<Terminal>, ProtocolError> {
    let mut next = 0;
    let mut current = None;
    let mut terminal = None;
    let mut record = Vec::new();
    loop {
        record.clear();
        let count = stdout
            .by_ref()
            .take(MAX_RECORD_BYTES)
            .read_until(b'\n', &mut record)
            .map_err(|error| ProtocolError::Read(error.kind()))?;
        if count == 0 {
            return Ok(terminal);
        }
        if terminal.is_some() {
            return Err(ProtocolError::UnexpectedEvent);
        }
        let line = record
            .strip_suffix(b"\n")
            .and_then(|bytes| std::str::from_utf8(bytes).ok())
            .ok_or(ProtocolError::InvalidRecord)?;
        let mut fields = line.split('\t');
        let (Some(version), Some(kind), Some(name), Some(code), None) = (
            fields.next(),
            fields.next(),
            fields.next(),
            fields.next(),
            fields.next(),
        ) else {
            return Err(ProtocolError::InvalidRecord);
        };
        if version != VERSION {
            return Err(ProtocolError::UnsupportedVersion);
        }
        match kind {
            "phase" if code == "-" => {
                let &(expected, phase) = PHASES.get(next).ok_or(ProtocolError::UnexpectedEvent)?;
                if name != expected {
                    return Err(ProtocolError::UnexpectedEvent);
                }
                current = Some((expected, phase));
                next += 1;
                on_phase(phase);
            }
            "done" if current == Some((name, Phase::Finalize)) && code == "-" => {
                terminal = Some(Terminal::Done);
            }
            "error" => {
                let (_, phase) = current
                    .filter(|&(expected, _)| expected == name)
                    .ok_or(ProtocolError::UnexpectedEvent)?;
                let code = ErrorCode::parse(phase, code).ok_or(ProtocolError::InvalidRecord)?;
                terminal = Some(Terminal::Error(phase, code));
            }
            _ => return Err(ProtocolError::UnexpectedEvent),
        }
    }
}

pub(super) fn resolve(terminal: Option<Terminal>, status: ExitStatus) -> Outcome {
    match (terminal, status.success()) {
        (Some(Terminal::Done), true) => Outcome::Succeeded,
        (Some(Terminal::Error(phase, code)), false) => Outcome::Failed(phase, code),
        _ => Outcome::Indeterminate,
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::io::BufReader;
    use std::os::unix::process::ExitStatusExt;

    const VALIDATE: &str = "PRATA_EXECUTOR_V1\tphase\tvalidate\t-\n";
    const DONE: &str = "PRATA_EXECUTOR_V1\tdone\tfinalize\t-\n";
    const SUCCESS: &str = concat!(
        "PRATA_EXECUTOR_V1\tphase\tvalidate\t-\n",
        "PRATA_EXECUTOR_V1\tphase\tverify_media\t-\n",
        "PRATA_EXECUTOR_V1\tphase\tstorage\t-\n",
        "PRATA_EXECUTOR_V1\tphase\tdeploy\t-\n",
        "PRATA_EXECUTOR_V1\tphase\tconfigure\t-\n",
        "PRATA_EXECUTOR_V1\tphase\tboot\t-\n",
        "PRATA_EXECUTOR_V1\tphase\tfinalize\t-\n",
        "PRATA_EXECUTOR_V1\tdone\tfinalize\t-\n",
    );

    fn parse(stdout: &str) -> Result<Option<Terminal>, ProtocolError> {
        read_events(stdout.as_bytes(), |_| {})
    }

    #[test]
    fn streams_phases_and_requires_a_successful_exit() {
        let mut phases = Vec::new();
        let stdout = BufReader::with_capacity(3, SUCCESS.as_bytes());
        let terminal = read_events(stdout, |phase| phases.push(phase)).unwrap();
        assert_eq!(terminal, Some(Terminal::Done));
        assert_eq!(
            phases,
            [
                Phase::Validate,
                Phase::VerifyMedia,
                Phase::Storage,
                Phase::Deploy,
                Phase::Configure,
                Phase::Boot,
                Phase::Finalize
            ]
        );
        assert_eq!(
            resolve(terminal, ExitStatus::from_raw(0)),
            Outcome::Succeeded
        );
        for abnormal in [1 << 8, 9] {
            assert_eq!(
                resolve(parse(SUCCESS).unwrap(), ExitStatus::from_raw(abnormal)),
                Outcome::Indeterminate
            );
        }
    }

    #[test]
    fn classifies_executor_error_and_inconsistent_status() {
        let rejected =
            format!("{VALIDATE}PRATA_EXECUTOR_V1\terror\tvalidate\tunsupported_environment\n");
        assert_eq!(
            resolve(parse(&rejected).unwrap(), ExitStatus::from_raw(1 << 8)),
            Outcome::Failed(Phase::Validate, ErrorCode::UnsupportedEnvironment)
        );
        assert_eq!(
            resolve(parse(&rejected).unwrap(), ExitStatus::from_raw(0)),
            Outcome::Indeterminate
        );
        let cleanup = SUCCESS.replace(DONE, "PRATA_EXECUTOR_V1\terror\tfinalize\tcleanup_failed\n");
        assert_eq!(
            parse(&cleanup),
            Ok(Some(Terminal::Error(
                Phase::Finalize,
                ErrorCode::CleanupFailed
            )))
        );
        let interrupted = format!("{VALIDATE}PRATA_EXECUTOR_V1\terror\tvalidate\tinterrupted\n");
        assert_eq!(
            resolve(parse(&interrupted).unwrap(), ExitStatus::from_raw(143 << 8)),
            Outcome::Failed(Phase::Validate, ErrorCode::Interrupted)
        );
    }

    #[test]
    fn eof_without_a_terminal_event_is_indeterminate() {
        for incomplete in ["", VALIDATE, SUCCESS.strip_suffix(DONE).unwrap()] {
            for status in [0, 9] {
                assert_eq!(
                    resolve(parse(incomplete).unwrap(), ExitStatus::from_raw(status)),
                    Outcome::Indeterminate
                );
            }
        }
    }

    #[test]
    fn rejects_invalid_order_and_trailing_events() {
        for invalid in [
            DONE.to_owned(),
            format!("{VALIDATE}{VALIDATE}"),
            SUCCESS.replace("PRATA_EXECUTOR_V1\tphase\tverify_media\t-\n", ""),
            format!("{VALIDATE}PRATA_EXECUTOR_V1\terror\tstorage\tstorage_failed\n"),
            format!("{SUCCESS}{DONE}"),
            format!("{SUCCESS}{VALIDATE}"),
            format!("{SUCCESS}\n"),
        ] {
            assert_eq!(parse(&invalid), Err(ProtocolError::UnexpectedEvent));
        }
    }

    #[test]
    fn rejects_unrecognized_or_malformed_records() {
        assert_eq!(
            parse(&VALIDATE.replace("V1", "V2")),
            Err(ProtocolError::UnsupportedVersion)
        );
        for malformed in [
            VALIDATE.trim_end().to_owned(),
            VALIDATE.replace('\n', "\textra\n"),
            format!("{VALIDATE}PRATA_EXECUTOR_V1\terror\tvalidate\tstorage_failed\n"),
            format!("{}\n", "x".repeat(4096)),
        ] {
            assert_eq!(parse(&malformed), Err(ProtocolError::InvalidRecord));
        }
        assert_eq!(
            read_events(&b"\xff\n"[..], |_| {}),
            Err(ProtocolError::InvalidRecord)
        );
    }
}
