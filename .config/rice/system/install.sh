#!/bin/sh
# System part of the rice (run once with sudo):
#   sudo ~/.config/rice/system/install.sh
# Installs a pacman hook so the theme is re-applied (as you, in your session)
# right after pacman updates any of the themed apps, points Firefox's new
# tab at the rice's page, and sets up gaming: disk I/O schedulers and MSI
# Cooler Boost for GameMode.
set -eu
user="${SUDO_USER:-}"
[ -n "$user" ] && [ "$(id -u)" = 0 ] || { echo "run it with sudo" >&2; exit 1; }
install -d -m 755 /etc/pacman.d/hooks
cat > /etc/pacman.d/hooks/90-rice-theme.hook <<HOOK
[Trigger]
Operation = Install
Operation = Upgrade
Type = Package
Target = firefox
Target = spicetify-cli
Target = obsidian
Target = zed
Target = gnome-text-editor
Target = noctalia
Target = quickshell
Target = adw-gtk-theme
Target = qt6ct
Target = breeze-icons
Target = hyprland

[Action]
Description = Re-applying the rice theme...
When = PostTransaction
Exec = /usr/bin/systemctl --user --machine=$user@.host start --no-block rice-apply.service
HOOK
echo "pacman hook installed: /etc/pacman.d/hooks/90-rice-theme.hook"

# Firefox: new tabs open the rice's page (~/.config/rice/firefox/newtab.html).
# Autoconfig files are not part of the firefox package, so updates keep them.
if [ -d /usr/lib/firefox ]; then
    install -d -m 755 /usr/lib/firefox/defaults/pref
    cat > /usr/lib/firefox/defaults/pref/rice-autoconfig.js <<CFG
pref("general.config.filename", "rice.cfg");
pref("general.config.obscure_value", 0);
pref("general.config.sandbox_enabled", false);
CFG
    home=$(getent passwd "$user" | cut -d: -f6)
    # Firefox shows the page at its real place (newtab.html is a link into
    # ~/dotfiles), so both paths count as the blank new tab
    real=$(readlink -f "$home/.config/rice/firefox/newtab.html")
    cat > /usr/lib/firefox/rice.cfg <<CFG
// rice: new tabs show ~/.config/rice/firefox/newtab.html (first line must be a comment)
try {
  const url = "file://$home/.config/rice/firefox/newtab.html";
  const { AboutNewTab } = ChromeUtils.importESModule("resource:///modules/AboutNewTab.sys.mjs");
  AboutNewTab.newTabURL = url;
  // count it as a blank page: the address bar stays empty and focused, ready to type
  const blank = [url, "file://$real"];
  Services.obs.addObserver(win => {
    try { for (const u of blank) if (win.gInitialPages && !win.gInitialPages.includes(u)) win.gInitialPages.push(u); } catch (e) {}
  }, "browser-delayed-startup-finished");
} catch (e) {}
CFG
    chmod 644 /usr/lib/firefox/rice.cfg
    echo "firefox new tab page installed: /usr/lib/firefox/rice.cfg"
fi

# Login screen sync: lets this user (only) copy the wallpaper and colours to
# the login greeter without a password (noctalia's greeter-sync action).
rule="$(getent passwd "$user" | cut -d: -f6)/.config/noctalia/polkit/49-noctalia-greeter-sync.rules"
if [ -f "$rule" ]; then
    install -d -m 755 /etc/polkit-1/rules.d
    sed "s/@USER@/$user/g" "$rule" > /etc/polkit-1/rules.d/49-noctalia-greeter-sync.rules
    chmod 644 /etc/polkit-1/rules.d/49-noctalia-greeter-sync.rules
    echo "polkit rule installed for $user"
fi

# Disk I/O schedulers: NVMe and SATA SSDs need no reordering, so NVMe gets
# "none" (least overhead) instead of CachyOS's kyber. Same file name as
# CachyOS's rule in /usr/lib/udev/rules.d, so this one replaces it.
cat > /etc/udev/rules.d/60-ioschedulers.rules <<RULES
# rice (~/.config/rice/system/install.sh): I/O schedulers per disk type
# HDD
ACTION=="add|change", KERNEL=="sd[a-z]*", ATTR{queue/rotational}=="1", ATTR{queue/scheduler}="bfq"
# SATA SSD, SD card
ACTION=="add|change", KERNEL=="sd[a-z]*|mmcblk[0-9]*", ATTR{queue/rotational}=="0", ATTR{queue/scheduler}="mq-deadline"
# NVMe SSD
ACTION=="add|change", KERNEL=="nvme[0-9]*n[0-9]*", ATTR{queue/rotational}=="0", ATTR{queue/scheduler}="none"
RULES
udevadm control --reload
udevadm trigger --subsystem-match=block --action=change
echo "I/O scheduler rule installed: /etc/udev/rules.d/60-ioschedulers.rules"

# MSI Cooler Boost for games: a root helper that GameMode's hook
# (~/.config/rice/bin/rice-gamemode) runs through pkexec, without a password
# for this user. It accepts only on / off / status and changes one bit: bit 7
# of embedded controller register 0x98 (the same switch Open Freeze Center
# uses). MSI laptops only, and only with ec_sys write support set up.
if [ "$(cat /sys/class/dmi/id/sys_vendor 2>/dev/null)" = "Micro-Star International Co., Ltd." ] &&
   grep -qs 'write_support=1' /etc/modprobe.d/ec_sys.conf; then
    install -d -m 755 /usr/local/libexec
    cat > /usr/local/libexec/rice-cooler-boost <<'HELPER'
#!/bin/sh
# rice-cooler-boost on|off|status: MSI Cooler Boost (fans at full speed).
# Installed by ~/.config/rice/system/install.sh; run through pkexec.
set -eu
PATH=/usr/bin
ec=/sys/kernel/debug/ec/ec0/io
reg=152   # 0x98
[ -e "$ec" ] || { echo "rice-cooler-boost: $ec missing (ec_sys not loaded)" >&2; exit 1; }
cur=$(od -An -tu1 -j"$reg" -N1 "$ec" | tr -d ' ')
case "${1:-}" in
    on)  new=$((cur | 128)) ;;
    off) new=$((cur & 127)) ;;
    status) [ $((cur & 128)) -ne 0 ] && echo on || echo off; exit 0 ;;
    *) echo "usage: rice-cooler-boost on|off|status" >&2; exit 2 ;;
esac
[ "$new" = "$cur" ] && exit 0
printf "\\$(printf %o "$new")" | dd of="$ec" bs=1 seek="$reg" count=1 conv=notrunc status=none
HELPER
    chown root:root /usr/local/libexec/rice-cooler-boost
    chmod 755 /usr/local/libexec/rice-cooler-boost
    install -d -m 755 /usr/share/polkit-1/actions
    cat > /usr/share/polkit-1/actions/local.rice.cooler-boost.policy <<'POLICY'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE policyconfig PUBLIC
 "-//freedesktop//DTD PolicyKit Policy Configuration 1.0//EN"
 "http://www.freedesktop.org/software/polkit/policyconfig-1.dtd">
<policyconfig>
  <vendor>rice</vendor>
  <action id="local.rice.cooler-boost">
    <description>Switch MSI Cooler Boost</description>
    <message>Authentication is required to switch Cooler Boost</message>
    <defaults>
      <allow_any>auth_admin</allow_any>
      <allow_inactive>auth_admin</allow_inactive>
      <allow_active>auth_admin_keep</allow_active>
    </defaults>
    <annotate key="org.freedesktop.policykit.exec.path">/usr/local/libexec/rice-cooler-boost</annotate>
  </action>
</policyconfig>
POLICY
    # GameMode runs the hook from a user service (outside the login session),
    # so this can't require an active session; the helper only flips the fans
    cat > /etc/polkit-1/rules.d/49-rice-cooler-boost.rules <<RULE
// rice: lets $user switch MSI Cooler Boost (/usr/local/libexec/rice-cooler-boost)
// without a password. Covers this one action only.
polkit.addRule(function (action, subject) {
    if (action.id == "local.rice.cooler-boost" && subject.user == "$user") {
        return polkit.Result.YES;
    }
});
RULE
    chmod 644 /etc/polkit-1/rules.d/49-rice-cooler-boost.rules
    echo "Cooler Boost helper installed: /usr/local/libexec/rice-cooler-boost"
fi
