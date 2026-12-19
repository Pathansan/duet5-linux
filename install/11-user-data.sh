#!/bin/bash
# Adds desktop settings and the Steam app (no games, no Proton) to the new system on the USB drive.
set -euo pipefail
[ "$EUID" = 0 ]; M=/mnt/build; H=/home/duet; N=$M$H
grep -q '^EXIT 0' /var/tmp/10.log || { echo "build has not finished successfully"; exit 1; }
[ "$(lsblk -no LABEL /dev/sda3)" = duet5-usb ]; [ -z "$(pgrep -x steam)" ] || { echo "Steam is running, close it first"; exit 1; }
mountpoint -q $M || { mkdir -p $M; mount -o compress=zstd:1,noatime /dev/sda3 $M; }; trap 'umount $M' EXIT
mkdir -p "$N/.config" "$N/.local/share"
for f in kdeglobals kdedefaults plasma-org.kde.plasma.desktop-appletsrc plasmashellrc plasma-localerc plasmanotifyrc kwinrc kcminputrc kcmfonts kglobalshortcutsrc kconf_updaterc kactivitymanagerdrc powerdevilrc powermanagementprofilesrc ksmserverrc ktimezonedrc kiorc trashrc mimeapps.list gtk-3.0 gtk-4.0 gtkrc gtkrc-2.0 xsettingsd dolphinrc konsolerc konsolesshconfig katerc katevirc kate spectaclerc arkrc systemmonitorrc touchpadxlibinputrc bluedevilglobalrc user-dirs.dirs user-dirs.locale; do [ ! -e "$H/.config/$f" ] || cp -a "$H/.config/$f" "$N/.config/"; done
for f in kactivitymanagerd plasmashell plasma-systemmonitor konsole kate icons dolphin user-places.xbel kscreen; do [ ! -e "$H/.local/share/$f" ] || cp -a "$H/.local/share/$f" "$N/.local/share/"; done
for f in .face .face.icon .bashrc .gtkrc-2.0; do [ ! -e "$H/$f" ] || cp -a "$H/$f" "$N/"; done
[ ! -e /var/lib/sddm/state.conf ] || cp -a --no-preserve=ownership /var/lib/sddm/state.conf $M/var/lib/sddm/
for d in Desktop Documents Downloads Music Pictures Videos; do mkdir -p "$N/$d"; done
echo "== Steam app only"
rsync -a "$H/.local/share/Steam" "$N/.local/share/" --exclude='/Steam/steamapps' --exclude='/Steam/compatibilitytools.d' --exclude='/Steam/config/htmlcache' --exclude='/Steam/logs' --exclude='/Steam/dumps' --exclude='/Steam/depotcache'
mkdir -p "$N/.local/share/Steam/steamapps/common"; cp -a "$H/.steam" "$N/"; rm -f "$N/.steam/steam.pid" "$N/.steam/steam.pipe"
echo "== Megabonk save"; S="$H/.local/share/Steam/steamapps/compatdata/3405340/pfx/drive_c/users/steamuser/AppData/LocalLow/Ved/Megabonk"
D="$N/.local/share/Steam/steamapps/compatdata/3405340/pfx/drive_c/users/steamuser/AppData/LocalLow/Ved"; mkdir -p "$N/Documents/megabonk-save-backup"; cp -a "$S" "$N/Documents/megabonk-save-backup/"; echo "will go back to: ${D#"$M"}"
install -m755 /home/duet/duet5/steam/steam $M/usr/local/bin/steam
mkdir -p $M/usr/local/share/applications; printf '[Desktop Entry]\nType=Application\nName=Steam (ARM64)\nExec=/usr/local/bin/steam %%U\nIcon=steam\nCategories=Game;\nMimeType=x-scheme-handler/steam;\n' > $M/usr/local/share/applications/steam-arm64.desktop
mkdir -p "$N/.config/pipewire/pipewire.conf.d"; cat > "$N/.config/pipewire/pipewire.conf.d/quad-upmix.conf" <<'P'
context.modules = [
  { name = libpipewire-module-loopback
    args = {
      node.description = "Quad Upmix"
      audio.position = [ FL FR ]
      capture.props = { node.name = "quad_upmix_in" media.class = "Audio/Sink" }
      playback.props = {
        node.name = "quad_upmix_out"
        target.object = "alsa_output.platform-sound.HiFi__Speaker__sink"
        audio.position = [ FL FR RL RR ]
        node.passive = true
        stream.dont-remix = true
        channelmix.upmix = true
        channelmix.upmix-method = simple
      }
    }
  }
]
P
# fullscreen games show a black picture with Mesa 26.3 if KWin suspends compositing
printf "\n[Compositing]\nWindowsBlockCompositing=false\n" >> "$N/.config/kwinrc"
chown -R 1001:1001 "$N"
echo "== checks"; chroot $M /usr/sbin/runuser -u duet -- bash -c 'S=~/.local/share/Steam/steamrtarm64; for f in steam steamui.so steamwebhelper; do echo "$f: $(LD_LIBRARY_PATH=$S ldd $S/$f 2>/dev/null | awk "/not found/{print \$1}" | paste -sd" " | sed "s/^$/ok/")"; done'
du -sh "$N/.local/share/Steam" | cut -f1; df -h $M | tail -1; sync
