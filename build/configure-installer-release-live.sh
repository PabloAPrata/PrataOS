#!/usr/bin/env bash
# Configure only a freshly extracted Full RC1 live image, never the target Stage4.
set -euo pipefail
[[ $# == 1 && $EUID == 0 ]] || { echo 'Uso: configure-installer-release-live.sh ROOT_LIVE (root)' >&2; exit 1; }
root=$(realpath -e -- "$1")
[[ $root != / && -d $root && ! -L $1 ]]
for p in etc/passwd etc/shadow etc/systemd/system etc/polkit-1/rules.d usr/lib/systemd/system/prata-qa-engine.service usr/lib/prata-installer/engine usr/share/prata-installer/trust/full-manifest.ref usr/share/prata-installer/trust/full-manifest.ref.sig usr/share/prata-installer/trust/releases.gpg; do
    [[ $(realpath -m "$root/$p") == "$root/$p" ]] || { echo "Caminho inseguro: $p" >&2; exit 1; }
done
[[ -x $root/usr/lib/prata-installer/engine && -x $root/usr/bin/prata-installer ]]
[[ -f $root/usr/share/prata-installer/trust/full-manifest.ref && ! -e $root/usr/share/prata-installer/trust/core-manifest.ref ]]
grep -Eq '^PRATA_FULL_MANIFEST_V1[[:space:]]+[0-9a-f]{64}$' "$root/usr/share/prata-installer/trust/full-manifest.ref"
gpgv --keyring "$root/usr/share/prata-installer/trust/releases.gpg" "$root/usr/share/prata-installer/trust/full-manifest.ref.sig" "$root/usr/share/prata-installer/trust/full-manifest.ref"
# No live password or administrator group is needed or added.
awk -F: '$1=="plasmaqa" && $3>=1000 && $3<65534 && $6=="/home/plasmaqa" {n++} END{exit n!=1}' "$root/etc/passwd"
awk -F: '($1=="root" || $1=="plasmaqa") && $2 ~ /^[!*]/ {n++} END{exit n!=2}' "$root/etc/shadow"
[[ $(chroot "$root" id -G plasmaqa) == "$(chroot "$root" id -g plasmaqa)" ]]
unit="$root/usr/lib/systemd/system/prata-qa-engine.service"
[[ $(grep -c '^ExecStart=' "$unit") == 1 ]]
if grep -Fxq 'ExecStart=/usr/lib/prata-installer/engine --system' "$unit"; then
    sed -i 's@^ExecStart=/usr/lib/prata-installer/engine --system$@ExecStart=/usr/lib/prata-installer/engine --system-install@' "$unit"
fi
grep -Fx 'ExecStart=/usr/lib/prata-installer/engine --system-install' "$unit"
# Do not allow a QA override to silently replace the production start command.
[[ ! -e $root/etc/systemd/system/prata-qa-engine.service && ! -e $root/etc/systemd/system/prata-qa-engine.service.d && ! -e $root/usr/lib/systemd/system/prata-qa-engine.service.d ]]
# Live-only policy. Never install this rule in the signed target payload.
install -d -m755 "$root/etc/polkit-1/rules.d"
rule="$root/etc/polkit-1/rules.d/00-prata-live-install.rules"
[[ ! -L $rule ]]
install -m644 -o 0 -g 0 /dev/null "$rule"
cat > "$rule" <<'RULE'
// Live installer only. The Engine still validates the plan, consent and media.
polkit.addRule(function(action, subject) {
    if (action.id !== "org.prataos.installer.write") {
        return polkit.Result.NOT_HANDLED;
    }
    if (subject.user !== "plasmaqa") {
        return polkit.Result.NO;
    }
    // A normal session-scoped process is handled as before.
    if (subject.local === true && subject.active === true && subject.seat === "seat0") {
        return polkit.Result.YES;
    }
    // Plasma launches desktop applications via the per-user systemd manager.
    // Do not infer a local active session merely from the account name.
    if (subject.seat && subject.seat !== "seat0") {
        return polkit.Result.NO;
    }
    var pid = String(subject.pid);
    if (!/^[1-9][0-9]*$/.test(pid)) {
        return polkit.Result.NO;
    }
    try {
        var session = polkit.spawn(["/usr/bin/loginctl", "show-seat", "seat0", "--property=ActiveSession", "--value"]).trim();
        if (!/^[A-Za-z0-9]+$/.test(session)) {
            return polkit.Result.NO;
        }
        var text = polkit.spawn(["/usr/bin/loginctl", "show-session", session,
            "--property=Name", "--property=User", "--property=Seat", "--property=Type",
            "--property=Class", "--property=Active", "--property=Remote", "--property=Service"]);
        var props = {};
        text.trim().split("\n").forEach(function(line) {
            var pos = line.indexOf("=");
            if (pos > 0) { props[line.slice(0, pos)] = line.slice(pos + 1); }
        });
        if (props.Name !== "plasmaqa" || !/^[1-9][0-9]*$/.test(props.User || "") ||
            props.Seat !== "seat0" || props.Type !== "wayland" || props.Class !== "user" ||
            props.Active !== "yes" || props.Remote !== "no" || !/^sddm(-autologin)?$/.test(props.Service || "")) {
            return polkit.Result.NO;
        }
        // Require the observed desktop application scope, not a remote or unrelated process.
        var prefix = "0::/user.slice/user-" + props.User + ".slice/user@" + props.User + ".service/app.slice/";
        var cgroup = polkit.spawn(["/usr/bin/cat", "/proc/" + pid + "/cgroup"]).trim();
        if (cgroup.indexOf(prefix) !== 0 ||
            !/^app-org\.prataos\.Installer@[A-Za-z0-9_-]+\.service$/.test(cgroup.slice(prefix.length))) {
            return polkit.Result.NO;
        }
        // Check that the foreground session did not change during the lookup.
        if (polkit.spawn(["/usr/bin/loginctl", "show-seat", "seat0", "--property=ActiveSession", "--value"]).trim() !== session) {
            return polkit.Result.NO;
        }
        polkit.log("Prata Live: authorized installer in active local Plasma app scope");
        return polkit.Result.YES;
    } catch (error) {
        polkit.log("Prata Live: logind session verification failed");
        return polkit.Result.NO;
    }
});
RULE
# Remove the QA serial root autologin; the default locked accounts stay locked.
serial="$root/etc/systemd/system/serial-getty@ttyS0.service.d/prata-qa-live.conf"
if [[ -e $serial ]]; then
    [[ ! -L $serial ]]
    grep -Fq -- '--autologin root' "$serial"
    rm -- "$serial"
fi
systemctl --root="$root" disable serial-getty@ttyS0.service
systemctl --root="$root" enable prata-qa-engine.service
systemctl --root="$root" is-enabled prata-qa-engine.service
# Catch remaining explicit root autologin or an enabled debug shell.
# grep exit 1 means no matches; any scan error must stop the build.
if grep -rE --include='*.conf' --include='*.service' -- '--autologin[[:space:]]+root([[:space:]]|$)' "$root/etc/systemd/system"; then
    echo 'Autologin root restante: revisar.' >&2; exit 1
else
    rc=$?
    [[ $rc == 1 ]] || { echo 'Falha na verificacao de autologin.' >&2; exit 1; }
fi
if systemctl --root="$root" is-enabled --quiet debug-shell.service; then
    echo 'Debug shell habilitado: revisar.' >&2; exit 1
fi
printf 'LIVE_INSTALL_DEFAULT_OK\n'
