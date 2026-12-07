use crate::inventory::ReadResult;
use crate::plan::Target;
use std::fs::{self, File};
use std::io::{self, Read, Write};
use std::os::unix::fs::MetadataExt;
use std::path::{Path, PathBuf};
use std::process::{Command, Stdio};

const REFERENCE: &str = "/usr/share/prata-installer/trust/core-manifest.ref";
const SIGNATURE: &str = "/usr/share/prata-installer/trust/core-manifest.ref.sig";
const KEYRING: &str = "/usr/share/prata-installer/trust/releases.gpg";
pub(super) const INSTALLER: &str = "/usr/lib/prata-installer/install-core.sh";
const PROFILE: &str = "virtual";

pub(super) fn require_system_file(path: &Path) -> io::Result<PathBuf> {
    let resolved = path.canonicalize()?;
    for (leaf, allow_aliases) in [(path, true), (resolved.as_path(), false)] {
        for entry in leaf.ancestors() {
            let metadata = fs::symlink_metadata(entry)?;
            // Gentoo profiles may make /usr/lib an alias of /usr/lib64.
            let alias = allow_aliases && entry != leaf && metadata.file_type().is_symlink();
            let normal = (if entry == leaf {
                metadata.is_file()
            } else {
                metadata.is_dir()
            }) && metadata.mode() & 0o022 == 0;
            if metadata.uid() != 0 || !(alias || normal) {
                return Err(io::Error::other(format!(
                    "Untrusted system path: {}",
                    entry.display()
                )));
            }
        }
    }
    Ok(resolved)
}

fn command(limit: &str, executable: &str) -> Command {
    let mut command = Command::new("/usr/bin/timeout");
    command
        .args(["--kill-after=2s", limit, executable])
        .current_dir("/")
        .env_clear()
        .env("PATH", "/usr/sbin:/usr/bin:/sbin:/bin")
        .env("LC_ALL", "C");
    command
}

fn verify_reference(reference: &Path, signature: &Path, keyring: &Path) -> ReadResult<String> {
    // Accept exactly one compact record and pass the same bytes to gpgv.
    let mut raw = Vec::new();
    File::open(reference)?.take(129).read_to_end(&mut raw)?;
    let text = std::str::from_utf8(&raw)?;
    let digest = text
        .strip_prefix("PRATA_CORE_MANIFEST_V1\t")
        .and_then(|record| record.strip_suffix('\n'))
        .filter(|hash| {
            hash.len() == 64
                && hash
                    .bytes()
                    .all(|byte| byte.is_ascii_digit() || (b'a'..=b'f').contains(&byte))
        })
        .ok_or_else(|| io::Error::other("Invalid Core release reference"))?;

    let mut signature_check = command("10s", "/usr/bin/gpgv")
        .args(["--weak-digest", "SHA1", "--keyring"])
        .arg(keyring)
        .arg("--")
        .arg(signature)
        .arg("-")
        .stdin(Stdio::piped())
        .stdout(Stdio::null())
        .stderr(Stdio::null())
        .spawn()?;
    let written = signature_check
        .stdin
        .take()
        .ok_or_else(|| io::Error::other("Missing signature verification input"))?
        .write_all(&raw);
    let status = signature_check.wait()?;
    written?;
    if !status.success() {
        return Err(io::Error::other("Core release reference signature rejected").into());
    }
    Ok(digest.to_owned())
}

fn match_evidence(text: &str, digest: &str, target: &Target) -> io::Result<()> {
    let mut lines = text.lines();
    let media = format!("PRATA_PREFLIGHT_V1\t{PROFILE}\t{digest}");
    let disk = format!(
        "PRATA_DISK_V1\t{}\t{}",
        target.size_bytes, target.disk_sequence
    );
    if lines.next() != Some(media.as_str())
        || lines.next() != Some(disk.as_str())
        || lines.next().is_some()
    {
        return Err(io::Error::other(
            "Core preflight evidence does not match the plan",
        ));
    }
    Ok(())
}

fn run_installer(installer: &Path, digest: &str, target: &Target) -> ReadResult<()> {
    let disk: PathBuf = Path::new("/dev/disk/by-id").join(&target.device_id);
    let result = command("90s", "/bin/bash")
        .arg(installer)
        .arg("--preflight")
        .arg(disk)
        .args([PROFILE, digest])
        .stdin(Stdio::null())
        .stderr(Stdio::null())
        .output()?;
    if !result.status.success() {
        return Err(io::Error::other(format!("Core preflight failed: {}", result.status)).into());
    }
    match_evidence(std::str::from_utf8(&result.stdout)?, digest, target)?;
    Ok(())
}

pub fn verify(target: &Target) -> ReadResult<String> {
    let reference = require_system_file(Path::new(REFERENCE))?;
    let signature = require_system_file(Path::new(SIGNATURE))?;
    let keyring = require_system_file(Path::new(KEYRING))?;
    let installer = require_system_file(Path::new(INSTALLER))?;
    let digest = verify_reference(&reference, &signature, &keyring)?;
    // The first integrated release targets only the virtual Core profile.
    run_installer(&installer, &digest, target)?;
    Ok(digest)
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::os::unix::fs::DirBuilderExt;

    const A: &str = "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa";
    const B: &str = "bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb";

    #[test]
    #[ignore = "requires an isolated Gentoo QA mount namespace with a signed Core ISO and scsi_debug"]
    fn signed_core_runtime_on_gentoo() {
        let device_id = std::env::var("PRATA_QA_CORE_DEVICE").expect("QA scsi_debug by-id name");
        assert!(!device_id.contains('/'));
        let device = Path::new("/dev/disk/by-id").join(&device_id);
        let kernel_path = device.canonicalize().unwrap();
        let model_path = Path::new("/sys/class/block")
            .join(kernel_path.file_name().unwrap())
            .join("device/model");
        assert_eq!(fs::read_to_string(model_path).unwrap().trim(), "scsi_debug");
        let block_value = |argument| {
            let result = Command::new("/usr/sbin/blockdev")
                .arg(argument)
                .arg(&device)
                .output()
                .unwrap();
            assert!(result.status.success());
            std::str::from_utf8(&result.stdout)
                .unwrap()
                .trim()
                .parse::<u64>()
                .unwrap()
        };
        let target = Target {
            device_id,
            kernel_path: kernel_path.to_string_lossy().into_owned(),
            model: "scsi_debug".into(),
            size_bytes: block_value("--getsize64"),
            disk_sequence: block_value("--getdiskseq"),
        };
        verify(&target).expect("signed Core verification on Gentoo");
        let stale = Target {
            disk_sequence: target.disk_sequence + 1,
            ..target
        };
        let error = verify(&stale).unwrap_err();
        assert!(
            error
                .to_string()
                .contains("evidence does not match the plan")
        );
    }

    struct Scratch(PathBuf);

    impl Scratch {
        fn new() -> Self {
            let id = fs::read_to_string("/proc/sys/kernel/random/uuid").unwrap();
            let path = std::env::temp_dir().join(format!("prata-signature-{}", id.trim()));
            fs::DirBuilder::new().mode(0o700).create(&path).unwrap();
            Self(path)
        }
    }

    impl Drop for Scratch {
        fn drop(&mut self) {
            let _ = Command::new("/usr/bin/gpgconf")
                .arg("--homedir")
                .arg(&self.0)
                .args(["--kill", "gpg-agent"])
                .status();
            let _ = fs::remove_dir_all(&self.0);
        }
    }

    fn gpg(home: &Path, args: &[&str]) -> Vec<u8> {
        let result = Command::new("/usr/bin/gpg")
            .arg("--homedir")
            .arg(home)
            .args([
                "--batch",
                "--no-tty",
                "--pinentry-mode",
                "loopback",
                "--passphrase",
                "",
            ])
            .args(args)
            .output()
            .unwrap();
        assert!(
            result.status.success(),
            "{}",
            String::from_utf8_lossy(&result.stderr)
        );
        result.stdout
    }

    fn target() -> Target {
        Target {
            device_id: "wwn-fixture".into(),
            kernel_path: "/dev/prata-fixture".into(),
            model: "Fixture".into(),
            size_bytes: 9_000_000_000,
            disk_sequence: 41,
        }
    }

    #[test]
    fn rejects_changed_reference_and_signature_from_another_key() {
        let scratch = Scratch::new();
        let work = &scratch.0;
        let reference = work.join("core-manifest.ref");
        let signature = work.join("core-manifest.ref.sig");
        let keyring = work.join("releases.gpg");
        let path = |file: &Path| file.to_str().unwrap().to_owned();
        let record = |hash| format!("PRATA_CORE_MANIFEST_V1\t{hash}\n");
        fs::write(&reference, record(A)).unwrap();
        gpg(
            work,
            &[
                "--quick-generate-key",
                "Prata Fixture A",
                "ed25519",
                "sign",
                "0",
            ],
        );
        gpg(
            work,
            &[
                "--quick-generate-key",
                "Prata Fixture B",
                "ed25519",
                "sign",
                "0",
            ],
        );
        fs::write(&keyring, gpg(work, &["--export", "Prata Fixture A"])).unwrap();
        gpg(
            work,
            &[
                "--local-user",
                "Prata Fixture A",
                "--output",
                &path(&signature),
                "--detach-sign",
                &path(&reference),
            ],
        );
        assert_eq!(
            verify_reference(&reference, &signature, &keyring).unwrap(),
            A
        );

        fs::write(&reference, record(B)).unwrap();
        assert!(verify_reference(&reference, &signature, &keyring).is_err());

        fs::write(&reference, record(A)).unwrap();
        fs::remove_file(&signature).unwrap();
        gpg(
            work,
            &[
                "--local-user",
                "Prata Fixture B",
                "--output",
                &path(&signature),
                "--detach-sign",
                &path(&reference),
            ],
        );
        assert!(verify_reference(&reference, &signature, &keyring).is_err());
        fs::write(&reference, format!("{}{}", record(A), record(B))).unwrap();
        assert!(verify_reference(&reference, &signature, &keyring).is_err());
    }

    #[test]
    fn reads_only_preflight_and_requires_exact_media_and_disk_evidence() {
        let scratch = Scratch::new();
        let script = scratch.0.join("installer.sh");
        fs::write(
            &script,
            r#"
set -eu
[[ $# == 4 && $1 == --preflight && $2 == /dev/disk/by-id/wwn-fixture && $3 == virtual ]]
[[ -z ${PRATA_MEDIA+x} ]]
printf 'PRATA_PREFLIGHT_V1\tvirtual\t%s\nPRATA_DISK_V1\t9000000000\t41\n' "$4"
"#,
        )
        .unwrap();
        let mut target = target();
        assert!(run_installer(&script, A, &target).is_ok());
        target.disk_sequence = 42;
        assert!(run_installer(&script, A, &target).is_err());
        let evidence = format!("PRATA_PREFLIGHT_V1\tvirtual\t{A}\nPRATA_DISK_V1\t9000000000\t42\n");
        assert!(match_evidence(&evidence, B, &target).is_err());
        assert!(match_evidence(&(evidence + "unexpected\n"), A, &target).is_err());
    }
}
