use crate::plan::Target;
use serde::{Deserialize, Serialize, de::DeserializeOwned};
use std::collections::{BTreeMap, BTreeSet};
use std::error::Error;
use std::fs;
use std::io;
use std::os::unix::fs::FileTypeExt;
use std::path::{Path, PathBuf};
use std::process::Command;
use zbus::zvariant::Type;

pub type ReadResult<T> = Result<T, Box<dyn Error + Send + Sync>>;

const LIVE_MOUNT: &str = "/run/initramfs/live";
// Current Core executor minimum. The Full payload needs its own capacity check.
const MIN_DISK_BYTES: u64 = 8 * 1024 * 1024 * 1024;

#[derive(Debug, Serialize, Type)]
pub struct Inventory {
    uefi: bool,
    live_media_verified: bool,
    architecture: String,
    cpu_model: String,
    memory_bytes: u64,
    disks: Vec<Disk>,
}

#[derive(Debug, Serialize, Type)]
struct Disk {
    device_id: String,
    kernel_path: String,
    model: String,
    transport: String,
    size_bytes: u64,
    eligible: bool,
    reasons: Vec<&'static str>,
}

#[derive(Debug, Deserialize)]
struct DeviceTree {
    blockdevices: Vec<Node>,
}

#[derive(Debug, Deserialize)]
struct Node {
    kname: PathBuf,
    #[serde(rename = "maj:min")]
    dev: String,
    #[serde(rename = "type")]
    kind: String,
    model: Option<String>,
    tran: Option<String>,
    size: u64,
    ro: bool,
    mountpoints: Option<Vec<Option<String>>>,
    #[serde(default)]
    children: Vec<Node>,
}

#[derive(Debug, Deserialize)]
struct Mounts {
    filesystems: Vec<Mount>,
}

#[derive(Debug, Deserialize)]
struct Mount {
    #[serde(rename = "maj:min")]
    dev: String,
    fstype: String,
}

#[derive(Deserialize)]
struct Signatures {
    signatures: Vec<serde_json::Value>,
}

fn probe<T: DeserializeOwned>(program: &str, args: &[&str]) -> ReadResult<T> {
    let result = Command::new("/usr/bin/timeout")
        .args(["--kill-after=1s", "5s", program])
        .args(args)
        .env_clear()
        .env("PATH", "/usr/sbin:/usr/bin:/sbin:/bin")
        .env("LC_ALL", "C")
        .output()?;
    if !result.status.success() {
        return Err(io::Error::other(format!("{program}: {}", result.status)).into());
    }
    Ok(serde_json::from_slice(&result.stdout)?)
}

fn aliases(path: &Path) -> io::Result<BTreeMap<PathBuf, String>> {
    let mut ids = BTreeMap::new();
    let entries = match fs::read_dir(path) {
        Ok(entries) => entries,
        Err(err) if err.kind() == io::ErrorKind::NotFound => return Ok(ids),
        Err(err) => return Err(err),
    };
    for entry in entries {
        let entry = entry?;
        let name = entry.file_name();
        let Some(name) = name.to_str() else { continue };
        if name.chars().any(char::is_control) || !entry.file_type()?.is_symlink() {
            continue;
        }
        // udev may remove a stale link while lsblk is sampling its devices.
        let Ok(target) = entry.path().canonicalize() else {
            continue;
        };
        let Ok(metadata) = fs::metadata(&target) else {
            continue;
        };
        if !metadata.file_type().is_block_device() {
            continue;
        }
        let current = ids.entry(target).or_insert_with(|| name.to_owned());
        if id_priority(name) < id_priority(current) {
            *current = name.to_owned();
        }
    }
    Ok(ids)
}

fn id_priority(name: &str) -> (bool, &str) {
    (
        !(name.starts_with("wwn-") || name.starts_with("nvme-eui.")),
        name,
    )
}

fn descendants_contain(node: &Node, dev: &str) -> bool {
    node.dev == dev
        || node
            .children
            .iter()
            .any(|child| descendants_contain(child, dev))
}

fn owner_devices(tree: &DeviceTree, dev: &str) -> BTreeSet<String> {
    tree.blockdevices
        .iter()
        .filter(|root| {
            matches!(root.kind.as_str(), "disk" | "rom") && descendants_contain(root, dev)
        })
        .map(|root| root.dev.clone())
        .collect()
}

fn live_owners(tree: &DeviceTree) -> Option<BTreeSet<String>> {
    trace_live_owners(
        tree,
        |selector, location| {
            probe(
                "findmnt",
                &["--json", "--output", "MAJ:MIN,FSTYPE", selector, location],
            )
            .ok()
        },
        |device| {
            let backing =
                fs::read_to_string(format!("/sys/dev/block/{device}/loop/backing_file")).ok()?;
            let backing = backing.trim_end_matches('\n');
            let path = Path::new(backing);
            (path.is_absolute() && path.is_file()).then(|| backing.to_owned())
        },
    )
}

fn trace_live_owners(
    tree: &DeviceTree,
    mount_at: impl Fn(&str, &str) -> Option<Mounts>,
    backing_file: impl Fn(&str) -> Option<String>,
) -> Option<BTreeSet<String>> {
    let mut location = LIVE_MOUNT.to_owned();
    let mut visited = BTreeSet::new();
    for depth in 0..8 {
        let selector = if depth == 0 {
            "--mountpoint"
        } else {
            "--target"
        };
        let mounts = mount_at(selector, &location)?;
        let [mount] = mounts.filesystems.as_slice() else {
            return None;
        };
        if !matches!(
            mount.fstype.as_str(),
            "iso9660" | "udf" | "vfat" | "exfat" | "ext4"
        ) || !mount.dev.split_once(':').is_some_and(|(major, minor)| {
            major.parse::<u32>().is_ok() && minor.parse::<u32>().is_ok()
        }) || !visited.insert(mount.dev.clone())
        {
            return None;
        }
        let owners = owner_devices(tree, &mount.dev);
        if !owners.is_empty() {
            return Some(owners);
        }
        // A loop-mounted ISO belongs to the disk containing its backing file.
        location = backing_file(&mount.dev)?;
    }
    None
}

fn mounted(node: &Node) -> bool {
    node.mountpoints
        .iter()
        .flatten()
        .flatten()
        .any(|path| !path.is_empty())
        || node.children.iter().any(mounted)
}

fn assess(
    node: &Node,
    id: Option<&str>,
    live: Option<&BTreeSet<String>>,
    uefi: bool,
    signatures: impl FnOnce() -> ReadResult<bool>,
) -> Disk {
    let mut reasons = Vec::new();
    match live {
        None => reasons.push("live-media-unverified"),
        Some(owners) if owners.contains(&node.dev) => reasons.push("live-media"),
        Some(_) => {}
    }
    if !uefi {
        reasons.push("uefi-required");
    }
    if node.kind != "disk" {
        reasons.push("not-a-disk");
    }
    if id.is_none() {
        reasons.push("no-persistent-id");
    }
    if node.ro {
        reasons.push("read-only");
    }
    if node.size < MIN_DISK_BYTES {
        reasons.push("insufficient-capacity");
    }
    if !node.children.is_empty() {
        reasons.push("has-dependent-devices");
    }
    if mounted(node) {
        reasons.push("in-use");
    }
    if reasons.is_empty() {
        match signatures() {
            Ok(false) => {}
            Ok(true) => reasons.push("has-storage-signature"),
            Err(_) => reasons.push("signature-check-failed"),
        }
    }
    Disk {
        device_id: id.unwrap_or_default().to_owned(),
        kernel_path: node.kname.to_string_lossy().into_owned(),
        model: node.model.as_deref().unwrap_or_default().trim().to_owned(),
        transport: node.tran.clone().unwrap_or_default(),
        size_bytes: node.size,
        eligible: reasons.is_empty(),
        reasons,
    }
}

fn proc_value(contents: &str, key: &str) -> Option<String> {
    contents
        .lines()
        .filter_map(|line| line.split_once(':'))
        .find(|(name, _)| name.trim() == key)
        .map(|(_, value)| value.trim().into())
}

pub fn read() -> ReadResult<Inventory> {
    let tree: DeviceTree = probe(
        "lsblk",
        &[
            "--json",
            "--tree",
            "--bytes",
            "--paths",
            "--output",
            "NAME,KNAME,MAJ:MIN,TYPE,MODEL,TRAN,SIZE,RO,MOUNTPOINTS",
        ],
    )?;
    let ids = aliases(Path::new("/dev/disk/by-id"))?;
    let live = live_owners(&tree);
    let uefi = Path::new("/sys/firmware/efi").is_dir();
    let disks = tree
        .blockdevices
        .iter()
        .filter(|node| matches!(node.kind.as_str(), "disk" | "rom"))
        .map(|node| {
            assess(
                node,
                ids.get(&node.kname).map(String::as_str),
                live.as_ref(),
                uefi,
                || {
                    let path = node
                        .kname
                        .to_str()
                        .ok_or_else(|| io::Error::other("Invalid kernel path"))?;
                    let found: Signatures = probe(
                        "wipefs",
                        &["--no-act", "--json", "--output", "TYPE", "--", path],
                    )?;
                    Ok(!found.signatures.is_empty())
                },
            )
        })
        .collect();
    let cpu = fs::read_to_string("/proc/cpuinfo")?;
    let memory = fs::read_to_string("/proc/meminfo")?;
    let memory_bytes = proc_value(&memory, "MemTotal")
        .and_then(|value| {
            value
                .strip_suffix(" kB")?
                .trim()
                .parse::<u64>()
                .ok()?
                .checked_mul(1024)
        })
        .unwrap_or_default();
    Ok(Inventory {
        uefi,
        live_media_verified: live.is_some(),
        architecture: std::env::consts::ARCH.to_owned(),
        cpu_model: proc_value(&cpu, "model name").unwrap_or_default(),
        memory_bytes,
        disks,
    })
}

fn valid_device_id(id: &str) -> bool {
    !id.is_empty()
        && id.len() <= 255
        && !matches!(id, "." | "..")
        && !id.contains('/')
        && !id.chars().any(char::is_control)
}

fn device_identity(id: &str) -> ReadResult<(PathBuf, u64)> {
    let link = Path::new("/dev/disk/by-id").join(id);
    if !fs::symlink_metadata(&link)?.file_type().is_symlink() {
        return Err(io::Error::other("Expected a persistent device link").into());
    }
    let disk = link.canonicalize()?;
    if !fs::metadata(&disk)?.file_type().is_block_device() {
        return Err(io::Error::other("Expected a block device").into());
    }
    let name = disk
        .file_name()
        .ok_or_else(|| io::Error::other("Missing kernel device name"))?;
    let sequence = fs::read_to_string(Path::new("/sys/class/block").join(name).join("diskseq"))?
        .trim()
        .parse()?;
    if sequence == 0 {
        return Err(io::Error::other("Missing kernel disk sequence").into());
    }
    Ok((disk, sequence))
}

pub fn read_target(id: &str, size: u64) -> ReadResult<Target> {
    if !valid_device_id(id) {
        return Err(io::Error::other("Invalid persistent device ID").into());
    }
    let (path, disk_sequence) = device_identity(id)?;
    let disk = read()?
        .disks
        .into_iter()
        .find(|entry| {
            entry.device_id == id
                && entry.eligible
                && entry.size_bytes == size
                && Path::new(&entry.kernel_path) == path
        })
        .ok_or_else(|| io::Error::other("Destination changed or is ineligible"))?;
    if device_identity(id)? != (path, disk_sequence) {
        return Err(io::Error::other("Device identity changed during verification").into());
    }
    Ok(Target {
        device_id: disk.device_id,
        kernel_path: disk.kernel_path,
        model: disk.model,
        size_bytes: disk.size_bytes,
        disk_sequence,
    })
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn a_device_id_is_a_single_link_name() {
        assert!(valid_device_id("wwn-0x1234"));
        for invalid in ["", ".", "..", "../sda", "/dev/sda", "wwn-a\n"] {
            assert!(!valid_device_id(invalid));
        }
    }

    fn disk(dev: &str) -> Node {
        Node {
            kname: PathBuf::from("/dev/sda"),
            dev: dev.into(),
            kind: "disk".into(),
            model: None,
            tran: None,
            size: MIN_DISK_BYTES,
            ro: false,
            mountpoints: None,
            children: Vec::new(),
        }
    }

    fn unexpected_probe() -> ReadResult<bool> {
        panic!("a disk already rejected must not be probed")
    }

    #[test]
    fn unavailable_live_media_or_legacy_boot_denies_eligibility() {
        assert_eq!(
            assess(&disk("8:0"), Some("wwn-1"), None, false, unexpected_probe).reasons,
            ["live-media-unverified", "uefi-required"]
        );
    }

    #[test]
    fn mounted_children_and_missing_ids_are_excluded() {
        let live = BTreeSet::from(["11:0".into()]);
        let mut target = disk("8:0");
        let mut partition = disk("8:1");
        partition.kind = "part".into();
        partition.mountpoints = Some(vec![None, Some("[SWAP]".into())]);
        target.children.push(partition);
        assert_eq!(
            assess(&target, None, Some(&live), true, unexpected_probe).reasons,
            ["no-persistent-id", "has-dependent-devices", "in-use"]
        );
    }

    #[test]
    fn layered_live_media_protects_all_parent_disks() {
        let tree: DeviceTree = serde_json::from_str(r#"{"blockdevices":[
            {"kname":"/dev/sda","maj:min":"8:0","type":"disk","size":9000000000,"ro":false,
             "children":[{"kname":"/dev/sda1","maj:min":"8:1","type":"part","size":9000000000,"ro":false,
                "children":[{"kname":"/dev/dm-0","maj:min":"253:0","type":"raid1","size":9000000000,"ro":false}]}]},
            {"kname":"/dev/sdb","maj:min":"8:16","type":"disk","size":9000000000,"ro":false,
             "children":[{"kname":"/dev/dm-0","maj:min":"253:0","type":"raid1","size":9000000000,"ro":false}]}]}"#).unwrap();
        let live = owner_devices(&tree, "253:0");
        assert_eq!(live, BTreeSet::from(["8:0".into(), "8:16".into()]));
        for parent in &tree.blockdevices {
            let result = assess(
                parent,
                Some("wwn-parent"),
                Some(&live),
                true,
                unexpected_probe,
            );
            assert!(result.reasons.contains(&"live-media"));
            assert!(!result.eligible);
        }
    }

    #[test]
    fn loop_image_is_resolved_to_the_disk_of_its_backing_file() {
        let tree = DeviceTree {
            blockdevices: vec![disk("8:0")],
        };
        let mounts = |selector: &str, location: &str| {
            let (dev, fstype) = match (selector, location) {
                ("--mountpoint", LIVE_MOUNT) => ("7:0", "iso9660"),
                ("--target", "/media/live.iso") => ("8:0", "exfat"),
                _ => return None,
            };
            Some(Mounts {
                filesystems: vec![Mount {
                    dev: dev.into(),
                    fstype: fstype.into(),
                }],
            })
        };
        let backing = |dev: &str| (dev == "7:0").then(|| "/media/live.iso".into());
        assert_eq!(
            trace_live_owners(&tree, mounts, backing),
            Some(BTreeSet::from(["8:0".into()]))
        );
        assert_eq!(trace_live_owners(&tree, mounts, |_| None), None);
        assert_eq!(
            trace_live_owners(
                &tree,
                |_, path| mounts("--mountpoint", path),
                |_| Some(LIVE_MOUNT.into())
            ),
            None
        );
    }

    #[test]
    fn checks_for_signatures_and_fails_closed_on_probe_error() {
        let live = BTreeSet::from(["11:0".into()]);
        let target = disk("8:0");
        assert!(assess(&target, Some("wwn-1"), Some(&live), true, || Ok(false)).eligible);
        assert_eq!(
            assess(&target, Some("wwn-1"), Some(&live), true, || Ok(true)).reasons,
            ["has-storage-signature"]
        );
        assert_eq!(
            assess(&target, Some("wwn-1"), Some(&live), true, || Err(
                io::Error::other("denied").into()
            ))
            .reasons,
            ["signature-check-failed"]
        );
    }
}
