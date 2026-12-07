//! Internal launcher: the production path is admitted only after authorization and preflight.
use crate::executor_events::{self, Outcome, Phase};
use crate::plan::Target;
use crate::preflight::INSTALLER;
#[cfg(not(test))]
use crate::preflight::require_system_file;
use std::io::{self, BufReader, Read, Write};
use std::path::Path;
use std::os::unix::process::CommandExt;
use std::process::{Child, Command, Stdio};
use std::sync::Mutex;

const PATH: &str = "/usr/sbin:/usr/bin:/sbin:/bin";

struct Request<'a> {
    target: &'a Target,
    digest: &'a str,
    hostname: &'a str,
    user: &'a str,
    full_name: &'a str,
    keyboard: &'a str,
}

// Borrow secrets rather than copying them into command arguments or an owned buffer.
// Intentionally no Debug or Display implementation.
struct Credentials<'a> {
    confirmation: &'a str,
    user_password: &'a str,
    root_password: &'a str,
}

impl Credentials<'_> {
    // Taking ownership of stdin guarantees closure on both success and write error.
    fn send(self, child: &mut Child) -> io::Result<()> {
        let mut pipe = child.stdin.take().ok_or_else(|| {
            io::Error::new(io::ErrorKind::InvalidInput, "Executor input pipe unavailable")
        })?;
        for field in [self.confirmation, self.user_password, self.root_password] {
            pipe.write_all(field.as_bytes())?;
            pipe.write_all(&[0])?;
        }
        drop(pipe);
        Ok(())
    }
}

impl Request<'_> {
    fn validate(&self) -> io::Result<()> {
        let id = &self.target.device_id;
        let host = self.hostname.as_bytes();
        let user = self.user.as_bytes();
        let valid = !id.is_empty()
            && id.len() <= 255
            && !matches!(id.as_str(), "." | "..")
            && !id.contains('/')
            && !id.chars().any(char::is_control)
            && self.target.size_bytes > 0
            && self.target.disk_sequence > 0
            && self.digest.len() == 64
            && self.digest.bytes().all(|b| b.is_ascii_digit() || (b'a'..=b'f').contains(&b))
            && (1..=63).contains(&host.len())
            && host.first().is_some_and(u8::is_ascii_alphanumeric)
            && host.last().is_some_and(u8::is_ascii_alphanumeric)
            && host.iter().all(|b| b.is_ascii_alphanumeric() || *b == b'-')
            && crate::plan::valid_profile(self.full_name, self.keyboard)
            && (1..=31).contains(&user.len())
            && self.user != "root"
            && user.first().is_some_and(|b| b.is_ascii_lowercase() || *b == b'_')
            && user.iter().all(|b| b.is_ascii_lowercase() || b.is_ascii_digit() || matches!(*b, b'_' | b'-'));
        if !valid {
            return Err(io::Error::new(io::ErrorKind::InvalidInput, "Invalid executor request"));
        }
        Ok(())
    }

    // Validate before spawning. Match Bash's LC_ALL=C byte limits and control rules.
    fn credentials<'a>(
        &self,
        confirmation: &'a str,
        user_password: &'a str,
        root_password: &'a str,
    ) -> io::Result<Credentials<'a>> {
        self.validate()?;
        let expected = format!("FORMATAR {} {}", self.target.device_id, self.target.size_bytes);
        let valid_password = |value: &str| {
            (1..=1024).contains(&value.len()) && !value.bytes().any(|b| b.is_ascii_control())
        };
        if confirmation != expected || !valid_password(user_password)
            || !valid_password(root_password) || user_password == root_password
        {
            return Err(io::Error::new(io::ErrorKind::InvalidInput, "Invalid executor credentials or confirmation"));
        }
        Ok(Credentials { confirmation, user_password, root_password })
    }

    // Fixed argument order from install-core.sh; no shell command string or credentials.
    fn command_for(&self, script: &Path) -> io::Result<Command> {
        self.validate()?;
        let mut command = Command::new("/bin/bash");
        command.arg(script)
            .arg("--execute-plan-v2")
            .arg(Path::new("/dev/disk/by-id").join(&self.target.device_id))
            .arg(self.target.size_bytes.to_string())
            .arg(self.target.disk_sequence.to_string())
            .args([self.digest, self.hostname, self.user, self.full_name, self.keyboard])
            .current_dir("/")
            .env_clear()
            .env("PATH", PATH)
            .env("LC_ALL", "C")
            .stdin(Stdio::piped())
            .stdout(Stdio::piped())
            .stderr(Stdio::piped());
        Ok(command)
    }

    // Fixed privileged path, used after claiming an authorized write plan and
    // obtaining a fresh authenticated digest. Not compiled into test binaries.
    #[cfg(not(test))]
    fn system_command(&self) -> io::Result<Command> {
        self.validate()?;
        let script = require_system_file(Path::new(INSTALLER))?;
        for name in ["core-payload.sh", "storage-layout.sh", "install-kernel.sh"] {
            require_system_file(&script.with_file_name(name))?;
        }
        self.command_for(&script)
    }
}

// A single shared controller must be owned by the Engine when the authorized
// route is connected. Hold the guard until the child has been reaped.
#[derive(Default)]
pub(crate) struct ExecutionController {
    active: Mutex<()>,
}

#[derive(Debug, PartialEq, Eq)]
enum LaunchError {
    BusyOrUnavailable,
    Spawn(io::ErrorKind),
}

impl ExecutionController {
    // Harmless test fixtures only.
    #[cfg(test)]
    fn run(&self, command: Command, credentials: Credentials<'_>) -> Result<Outcome, LaunchError> {
        self.run_with(command, |child| credentials.send(child), |_| {})
    }

    // The sender can own the payload, so it is dropped immediately after handoff.
    // Acceptance describes a launched process, never successful completion.
    #[cfg(test)]
    fn run_with(
        &self,
        command: Command,
        send: impl FnOnce(&mut Child) -> io::Result<()>,
        accepted: impl FnOnce(bool),
    ) -> Result<Outcome, LaunchError> {
        self.run_with_events(command, send, accepted, |_| {})
    }

    fn run_with_events(
        &self,
        mut command: Command,
        send: impl FnOnce(&mut Child) -> io::Result<()>,
        accepted: impl FnOnce(bool),
        on_phase: impl FnMut(Phase),
    ) -> Result<Outcome, LaunchError> {
        let _guard = self.active.try_lock().map_err(|_| LaunchError::BusyOrUnavailable)?;
        // The bus may retain other copies of received descriptors. Apply the
        // allowlist in the child, atomically, before exec; keep only stdio.
        // Marking CLOEXEC (rather than closing) preserves Rust's exec-error pipe.
        // Fail closed on kernels that do not implement CLOSE_RANGE_CLOEXEC.
        unsafe {
            command.pre_exec(|| {
                let result = libc::syscall(
                    libc::SYS_close_range,
                    3 as libc::c_uint,
                    libc::c_uint::MAX,
                    libc::CLOSE_RANGE_CLOEXEC,
                );
                if result == 0 {
                    Ok(())
                } else {
                    Err(io::Error::last_os_error())
                }
            });
        }
        command.stderr(Stdio::piped());
        let mut child = command.spawn().map_err(|err| LaunchError::Spawn(err.kind()))?;
        let (terminal, sent, diagnostics_ok) = std::thread::scope(|scope| {
            // Start draining before delivering credentials. A bounded buffer and
            // a parallel reader prevent a full stderr pipe from stalling stdout.
            let worker = child.stderr.take().and_then(|stderr| {
                std::thread::Builder::new().spawn_scoped(scope, move || drain_stderr(stderr)).ok()
            });
            let sent = if worker.is_some() {
                send(&mut child).is_ok()
            } else {
                drop(send);
                drop(child.stdin.take());
                false
            };
            accepted(sent);
            // Drain even after malformed records so cleanup can finish.
            let terminal = child.stdout.take().and_then(|stdout| {
                let mut reader = BufReader::new(stdout);
                let result = executor_events::read_events(&mut reader, on_phase);
                if result.is_err() {
                    let _ = io::copy(&mut reader, &mut io::sink());
                }
                result.ok().flatten()
            });
            let diagnostics = worker.and_then(|worker| worker.join().ok()).and_then(Result::ok);
            match diagnostics {
                Some((0, false)) => {},
                Some((_, false)) => eprintln!("prata-engine: executor diagnostics suppressed"),
                Some((_, true)) => eprintln!("prata-engine: executor diagnostics exceeded limit; content suppressed"),
                None => eprintln!("prata-engine: executor diagnostic stream unavailable"),
            }
            (terminal, sent, diagnostics.is_some())
        });
        match child.wait() {
            Ok(status) if sent && diagnostics_ok => Ok(executor_events::resolve(terminal, status)),
            Ok(_) => Ok(Outcome::Indeterminate),
            Err(_) => {
                // Cannot prove that the child exited: fail closed for this
                // controller instead of allowing another installation.
                std::mem::forget(_guard);
                Ok(Outcome::Indeterminate)
            }
        }
    }
}

// Retain metadata only, never stderr content. Continue to EOF even above the cap.
const STDERR_LIMIT: usize = 64 * 1024;

fn drain_stderr(mut input: impl Read) -> io::Result<(usize, bool)> {
    let mut buffer = [0u8; 4096];
    let mut count = 0usize;
    let mut exceeded = false;
    loop {
        let read = input.read(&mut buffer);
        // stderr is untrusted and may contain secrets, even on error.
        unsafe { libc::explicit_bzero(buffer.as_mut_ptr().cast(), buffer.len()) };
        match read {
            Ok(0) => return Ok((count, exceeded)),
            Ok(n) => {
                exceeded |= n > STDERR_LIMIT - count;
                count = (count + n).min(STDERR_LIMIT);
            }
            Err(err) if err.kind() == io::ErrorKind::Interrupted => continue,
            Err(err) => return Err(err),
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::ffi::OsStr;
    use std::fs;
    use std::sync::atomic::{AtomicU64, Ordering};

    const DIGEST: &str = "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa";
    static NEXT: AtomicU64 = AtomicU64::new(0);

    fn target() -> Target {
        Target {
            device_id: "wwn-0x1234".into(),
            kernel_path: "/dev/sdb".into(),
            model: "QA".into(),
            size_bytes: 9663676416,
            disk_sequence: 42,
        }
    }

    fn request(target: &Target) -> Request<'_> {
        Request { target, digest: DIGEST, hostname: "prata-qa", user: "prataqa", full_name: "Prata QA", keyboard: "us-intl" }
    }

    fn fixture(script: &str) -> Command {
        let mut command = Command::new("/bin/bash");
        command.args(["-c", script]).env_clear().env("LC_ALL", "C")
            .stdin(Stdio::piped()).stdout(Stdio::piped()).stderr(Stdio::null());
        command
    }

    fn fixture_credentials() -> Credentials<'static> {
        Credentials { confirmation: "fixture", user_password: "user-fixture", root_password: "root-fixture" }
    }

    #[test]
    fn controller_refuses_concurrent_launch_and_releases_after_exit() {
        let controller = ExecutionController::default();
        let guard = controller.active.lock().unwrap();
        assert_eq!(controller.run(fixture("exit 0"), fixture_credentials()), Err(LaunchError::BusyOrUnavailable));
        drop(guard);
        for _ in 0..2 {
            assert_eq!(controller.run(fixture("/bin/cat >/dev/null; exit 0"), fixture_credentials()), Ok(Outcome::Indeterminate));
        }
    }

    #[test]
    fn controller_does_not_inherit_unsealed_parent_memfd() {
        use std::os::fd::{AsRawFd, FromRawFd, OwnedFd};

        // Empty test descriptor, deliberately created without CLOEXEC.
        let raw = unsafe { libc::memfd_create(c"prata-inheritance-fixture".as_ptr(), 0) };
        assert!(raw >= 0);
        let fd = unsafe { OwnedFd::from_raw_fd(raw) };
        assert_eq!(unsafe { libc::fcntl(fd.as_raw_fd(), libc::F_GETFD) }, 0);

        let script = r#"
            set -eu
            /bin/cat >/dev/null
            for fd in /proc/$$/fd/*; do
                link=$(/usr/bin/readlink "$fd") || continue
                [[ $link != *memfd:prata-inheritance-fixture* ]] || exit 71
            done
            for phase in validate verify_media storage deploy configure boot finalize; do
                printf 'PRATA_EXECUTOR_V1\tphase\t%s\t-\n' "$phase"
            done
            printf 'PRATA_EXECUTOR_V1\tdone\tfinalize\t-\n'
        "#;
        let controller = ExecutionController::default();
        assert_eq!(controller.run(fixture(script), fixture_credentials()), Ok(Outcome::Succeeded));
        // The parent still owns the descriptor and its flags were not changed.
        assert_eq!(unsafe { libc::fcntl(fd.as_raw_fd(), libc::F_GETFD) }, 0);
    }

    #[test]
    fn stderr_is_drained_concurrently_and_bounded() {
        assert_eq!(drain_stderr(&b"qa-secret"[..]).unwrap(), (9, false));
        assert_eq!(drain_stderr(io::repeat(0).take((STDERR_LIMIT + 1) as u64)).unwrap(), (STDERR_LIMIT, true));
        let script = r#"
            set -eu
            /usr/bin/head -c 131072 /dev/zero >&2
            /bin/cat >/dev/null
            for phase in validate verify_media storage deploy configure boot finalize; do
                printf 'PRATA_EXECUTOR_V1\tphase\t%s\t-\n' "$phase"
            done
            printf 'PRATA_EXECUTOR_V1\tdone\tfinalize\t-\n'
        "#;
        assert_eq!(ExecutionController::default().run(fixture(script), fixture_credentials()), Ok(Outcome::Succeeded));
    }

    #[test]
    fn controller_acknowledges_launch_and_retains_guard_during_monitoring() {
        use std::sync::mpsc;
        use std::time::Duration;
        let controller = ExecutionController::default();
        let (started_tx, started_rx) = mpsc::channel();
        let (release_tx, release_rx) = mpsc::channel();
        std::thread::scope(|scope| {
            let worker = scope.spawn(|| controller.run_with(
                fixture("/bin/cat >/dev/null; exit 0"),
                |child| fixture_credentials().send(child),
                move |accepted| {
                    started_tx.send(accepted).unwrap();
                    release_rx.recv_timeout(Duration::from_secs(5)).unwrap();
                },
            ));
            let accepted = started_rx.recv_timeout(Duration::from_secs(5));
            let busy = controller.run(fixture("exit 0"), fixture_credentials());
            let _ = release_tx.send(());
            assert_eq!(accepted, Ok(true));
            assert_eq!(busy, Err(LaunchError::BusyOrUnavailable));
            assert_eq!(worker.join().unwrap(), Ok(Outcome::Indeterminate));
        });
        assert_eq!(controller.run(fixture("/bin/cat >/dev/null; exit 0"), fixture_credentials()), Ok(Outcome::Indeterminate));
    }

    #[test]
    fn failed_spawn_never_acknowledges_launch() {
        let controller = ExecutionController::default();
        let result = controller.run_with(
            Command::new("/nonexistent/prata-qa-fixture"),
            |_| panic!("credentials sent without a process"),
            |_| panic!("launch acknowledged without a process"),
        );
        assert_eq!(result, Err(LaunchError::Spawn(io::ErrorKind::NotFound)));
    }

    #[test]
    fn controller_requires_valid_terminal_and_exit_status() {
        let controller = ExecutionController::default();
        let success = r#"/bin/cat >/dev/null
            for phase in validate verify_media storage deploy configure boot finalize; do
                printf 'PRATA_EXECUTOR_V1\tphase\t%s\t-\n' "$phase"
            done
            printf 'PRATA_EXECUTOR_V1\tdone\tfinalize\t-\n'"#;
        assert_eq!(controller.run(fixture(success), fixture_credentials()), Ok(Outcome::Succeeded));
        assert_eq!(controller.run(fixture(&format!("{success}\nexit 1")), fixture_credentials()), Ok(Outcome::Indeterminate));
        let failure = "/bin/cat >/dev/null; printf 'PRATA_EXECUTOR_V1\\tphase\\tvalidate\\t-\\nPRATA_EXECUTOR_V1\\terror\\tvalidate\\tinvalid_plan\\n'; exit 1";
        assert_eq!(controller.run(fixture(failure), fixture_credentials()), Ok(Outcome::Failed(executor_events::Phase::Validate, executor_events::ErrorCode::InvalidPlan)));
        assert_eq!(controller.run(fixture("/bin/cat >/dev/null; printf 'malformed\\n'; exit 0"), fixture_credentials()), Ok(Outcome::Indeterminate));
    }

    #[test]
    fn controller_releases_guard_after_spawn_failure() {
        let controller = ExecutionController::default();
        let missing = Command::new("/nonexistent/prata-qa-fixture");
        assert_eq!(controller.run(missing, fixture_credentials()), Err(LaunchError::Spawn(io::ErrorKind::NotFound)));
        assert_eq!(controller.run(fixture("/bin/cat >/dev/null; exit 0"), fixture_credentials()), Ok(Outcome::Indeterminate));
    }

    #[test]
    fn exact_arguments_and_clean_environment() {
        let target = target();
        let command = request(&target).command_for(Path::new(INSTALLER)).unwrap();
        assert_eq!(command.get_program(), OsStr::new("/bin/bash"));
        assert_eq!(command.get_current_dir(), Some(Path::new("/")));
        let args: Vec<_> = command.get_args().collect();
        assert_eq!(args, [INSTALLER, "--execute-plan-v2", "/dev/disk/by-id/wwn-0x1234",
            "9663676416", "42", DIGEST, "prata-qa", "prataqa", "Prata QA", "us-intl"].map(OsStr::new));
        let env: Vec<_> = command.get_envs().collect();
        assert_eq!(env.len(), 2);
        assert!(env.contains(&(OsStr::new("PATH"), Some(OsStr::new(PATH)))));
        assert!(env.contains(&(OsStr::new("LC_ALL"), Some(OsStr::new("C")))));
    }

    #[test]
    fn rejects_invalid_arguments_before_launch() {
        let mut disk = target();
        for id in ["", ".", "..", "../sda", "/dev/sda", "bad\nname"] {
            disk.device_id = id.into();
            assert!(request(&disk).validate().is_err());
        }
        disk = target();
        disk.disk_sequence = 0;
        assert!(request(&disk).validate().is_err());
        disk = target();
        disk.size_bytes = 0;
        assert!(request(&disk).validate().is_err());
        disk = target();
        let mut req = request(&disk);
        for digest in ["", "ABC", "not-a-hash"] {
            req.digest = digest;
            assert!(req.validate().is_err());
        }
        req.digest = DIGEST;
        for hostname in ["", "-bad", "bad-", "bad;command", "bad name"] {
            req.hostname = hostname;
            assert!(req.validate().is_err());
        }
        req.hostname = "prata-qa";
        req.full_name = "Invalid:Name";
        assert!(req.validate().is_err());
        req.full_name = "Prata QA";
        req.keyboard = "invalid";
        assert!(req.validate().is_err());
        req.keyboard = "us-intl";
        for user in ["", "root", "-bad", "UPPER", "bad:name", "bad\nname"] {
            req.user = user;
            assert!(req.validate().is_err());
        }
    }

    #[test]
    fn rejects_invalid_credentials_before_launch() {
        let disk = target();
        let req = request(&disk);
        let confirmation = "FORMATAR wwn-0x1234 9663676416";
        for bad in ["", "a\0b", "a\nb", "a\rb", "a\tb", "a\u{7f}b"] {
            assert!(req.credentials(confirmation, bad, "root-fixture").is_err());
            assert!(req.credentials(confirmation, "user-fixture", bad).is_err());
        }
        assert!(req.credentials(confirmation, &"x".repeat(1025), "root-fixture").is_err());
        assert!(req.credentials(confirmation, "user-fixture", &"é".repeat(513)).is_err());
        assert!(req.credentials(confirmation, "same", "same").is_err());
        assert!(req.credentials("SIMULAR wwn-0x1234 9663676416", "a", "b").is_err());
        assert!(req.credentials("FORMATAR wwn-0x1234 1", "a", "b").is_err());
        assert!(req.credentials(confirmation, &"x".repeat(1024), &"é".repeat(512)).is_ok());
    }

    #[test]
    fn sends_three_nul_records_and_closes_pipe() {
        let disk = target();
        let req = request(&disk);
        let credentials = req.credentials("FORMATAR wwn-0x1234 9663676416", "user fixture $ ", "root-fixture").unwrap();
        // Only a harmless reader; no production executor or device access.
        let mut child = Command::new("/bin/bash")
            .args(["-c", r#"
                set -eu
                [[ -p /proc/self/fd/0 ]]
                IFS= read -r -d '' -t 5 confirmation
                IFS= read -r -d '' -t 5 user_password
                IFS= read -r -d '' -t 5 root_password
                if IFS= read -r -d '' -n 1 -t 5 extra; then exit 1; else [[ $? == 1 ]]; fi
                [[ $confirmation == 'FORMATAR wwn-0x1234 9663676416' ]]
                [[ $user_password == 'user fixture $ ' && $root_password == 'root-fixture' ]]
                printf 'pipe-ok\n'
            "#])
            .env_clear().env("LC_ALL", "C")
            .stdin(Stdio::piped()).stdout(Stdio::piped()).stderr(Stdio::null())
            .spawn().unwrap();
        let result = credentials.send(&mut child);
        assert!(child.stdin.is_none());
        let output = child.wait_with_output().unwrap();
        assert!(result.is_ok());
        assert!(output.status.success());
        assert_eq!(output.stdout, b"pipe-ok\n");
        assert!(output.stderr.is_empty());
    }

    #[test]
    fn rejects_missing_input_pipe() {
        let disk = target();
        let credentials = request(&disk).credentials("FORMATAR wwn-0x1234 9663676416", "a", "b").unwrap();
        let mut child = Command::new("/bin/bash").args(["-c", "exit 0"])
            .stdin(Stdio::null()).spawn().unwrap();
        let result = credentials.send(&mut child);
        child.wait().unwrap();
        assert_eq!(result.unwrap_err().kind(), io::ErrorKind::InvalidInput);
    }

    #[test]
    fn launches_only_a_harmless_fixture_and_preserves_exit_status() {
        // A unique directory, created atomically; never touches any device.
        let dir = std::env::temp_dir().join(format!("prata-launcher-{}-{}", std::process::id(), NEXT.fetch_add(1, Ordering::Relaxed)));
        fs::create_dir(&dir).unwrap();
        struct Cleanup(std::path::PathBuf);
        impl Drop for Cleanup {
            fn drop(&mut self) { let _ = fs::remove_dir_all(&self.0); }
        }
        let _cleanup = Cleanup(dir.clone());
        let script = dir.join("fixture.sh");
        fs::write(&script, "printf '%s\\n' \"$@\"\nprintf 'diagnostic\\n' >&2\nexit 7\n").unwrap();
        let disk = target();
        let output = request(&disk).command_for(&script).unwrap().output().unwrap();
        assert_eq!(output.status.code(), Some(7));
        assert_eq!(String::from_utf8(output.stdout).unwrap(), format!("--execute-plan-v2\n/dev/disk/by-id/wwn-0x1234\n9663676416\n42\n{DIGEST}\nprata-qa\nprataqa\nPrata QA\nus-intl\n"));
        assert_eq!(output.stderr, b"diagnostic\n");
    }
}


// Production entrypoint: fixed system path, no caller-controlled command or environment.
#[cfg(not(test))]
pub(crate) fn run_system_write(
    controller: &ExecutionController,
    target: &Target,
    digest: &str,
    options: &crate::plan::InstallOptions,
    confirmation: &str,
    payload: crate::credential_payload::CredentialPayload,
    accepted: impl FnOnce(bool),
    on_phase: impl FnMut(Phase),
) -> Option<Outcome> {
    let request = Request { target, digest, hostname: &options.hostname, user: &options.user, full_name: &options.full_name, keyboard: &options.keyboard };
    if request.credentials(confirmation, payload.user_password(), payload.root_password()).is_err() {
        return None;
    }
    let command = request.system_command().ok()?;
    let result = controller.run_with_events(command, move |child| {
        let result = request.credentials(confirmation, payload.user_password(), payload.root_password())
            .and_then(|credentials| credentials.send(child));
        drop(payload);
        result
    }, accepted, on_phase);
    if !matches!(result, Ok(Outcome::Succeeded)) {
        eprintln!("prata-engine: executor outcome: {result:?}");
    }
    result.ok()
}

// Test-only bridge: never invokes the production installer.
#[cfg(test)]
pub(crate) fn run_credential_transport_fixture(
    payload: crate::credential_payload::CredentialPayload,
) -> bool {
    let target = Target {
        device_id: "wwn-prata-fixture".into(),
        kernel_path: "/dev/prata-fixture".into(),
        model: "Fixture".into(),
        size_bytes: 9_000_000_000,
        disk_sequence: 1,
    };
    let options = crate::plan::InstallOptions::with_profile("prata-qa".into(), "prataqa".into(), "Prata QA".into(), "us-intl".into()).unwrap();
    matches!(run_write_fixture(&ExecutionController::default(), &target, &"a".repeat(64), &options, "FORMATAR wwn-prata-fixture 9000000000", payload, FixtureEnding::Success, |_| {}, |_| {}), Some(Outcome::Succeeded))
}

#[cfg(test)]
#[derive(Clone, Copy, Default)]
pub(crate) enum FixtureEnding {
    #[default]
    Success,
    Failure,
    MissingTerminal,
}

#[cfg(test)]
pub(crate) fn run_write_fixture(
    controller: &ExecutionController,
    target: &Target,
    digest: &str,
    options: &crate::plan::InstallOptions,
    confirmation: &str,
    payload: crate::credential_payload::CredentialPayload,
    ending: FixtureEnding,
    accepted: impl FnOnce(bool),
    on_phase: impl FnMut(Phase),
) -> Option<Outcome> {
    use std::fs;
    use std::os::unix::fs::DirBuilderExt;
    struct Cleanup(std::path::PathBuf);
    impl Drop for Cleanup {
        fn drop(&mut self) { let _ = fs::remove_dir_all(&self.0); }
    }
    let request = Request { target, digest, hostname: &options.hostname, user: &options.user, full_name: &options.full_name, keyboard: &options.keyboard };
    if request.credentials(confirmation, payload.user_password(), payload.root_password()).is_err() {
        return None;
    }
    let Ok(id) = fs::read_to_string("/proc/sys/kernel/random/uuid") else { return None; };
    let dir = std::env::temp_dir().join(format!("prata-write-fixture-{}", id.trim()));
    if fs::DirBuilder::new().mode(0o700).create(&dir).is_err() { return None; }
    let _cleanup = Cleanup(dir.clone());
    let script = dir.join("fixture.sh");
    let body = r#"
        set -eu
        [[ $# == 9 && $1 == --execute-plan-v2 ]]
        [[ $2 == /dev/disk/by-id/wwn-prata-fixture && $3 == 9000000000 ]]
        [[ $4 =~ ^[1-9][0-9]*$ && $5 == aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa ]]
        [[ $6 == prata-qa && $7 == prataqa && $8 == "Prata QA" && $9 == us-intl ]]
        [[ -p /proc/self/fd/0 ]]
        for fd in /proc/$$/fd/*; do
            link=$(readlink "$fd") || continue
            [[ $link != *memfd:* ]]
        done
        IFS= read -r -d '' -t 5 confirmation
        IFS= read -r -d '' -t 5 user_password
        IFS= read -r -d '' -t 5 root_password
        [[ $confirmation == 'FORMATAR wwn-prata-fixture 9000000000' ]]
        [[ $user_password == 'qa-user' && $root_password == 'qa-root' ]]
        if IFS= read -r -d '' -n 1 -t 5 extra; then exit 1; else [[ $? == 1 ]]; fi
        unset confirmation user_password root_password extra
        for phase in validate verify_media storage deploy configure boot finalize; do
            printf 'PRATA_EXECUTOR_V1\tphase\t%s\t-\n' "$phase"
        done
    "#;
    let terminal = match ending {
        FixtureEnding::Success => "printf 'PRATA_EXECUTOR_V1\\tdone\\tfinalize\\t-\\n'\n",
        FixtureEnding::Failure => "printf 'PRATA_EXECUTOR_V1\\terror\\tfinalize\\tcleanup_failed\\n'\nexit 1\n",
        FixtureEnding::MissingTerminal => "exit 0\n",
    };
    if fs::write(&script, [body, terminal].concat()).is_err() { return None; }
    let Ok(command) = request.command_for(&script) else { return None; };
    let result = controller.run_with_events(command, move |child| {
        let result = request.credentials(confirmation, payload.user_password(), payload.root_password())
            .and_then(|credentials| credentials.send(child));
        drop(payload);
        result
    }, |sent| {
        WRITE_FIXTURE_CALLS.fetch_add(1, std::sync::atomic::Ordering::SeqCst);
        accepted(sent);
    }, on_phase);
    if !matches!(result, Ok(Outcome::Succeeded)) {
        // Only typed outcomes/error kinds: never log raw process output or secrets.
        eprintln!("prata QA: executor fixture outcome: {result:?}");
    }
    result.ok()
}

#[cfg(test)]
pub(crate) static WRITE_FIXTURE_CALLS:
    std::sync::atomic::AtomicUsize =
    std::sync::atomic::AtomicUsize::new(0);
