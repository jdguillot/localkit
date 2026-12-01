---
name: petkit-device-ops
description: Safe procedures for working on a PetKit NextGen device (Eversweet Ultra W7H, Yumshare) over telnet - backing up before the Localkit install, running the installer, setting the RTSP password, checking the camera stream, and rolling back. Use before running any command on a device.
---

# Working on a device over telnet

The device runs everything as root, and there is no documented way back to the
stock firmware. Before any command that writes to the device, say what it
changes and get the user's go-ahead.

**Access:** `telnet <device-ip>`, user `root`, password `while(&P`. This
password is published; telnet stays enabled after the install.

## How the W7H boots (firmware 456)

`/soc/scripts/system_init.sh` runs `/opt/app_init.sh` if that file exists, and
otherwise the stock `/app/script/app_init.sh`, which lives inside the read-only
app image `/opt/app.img`, mounted at `/app`. A stock W7H has **no**
`/opt/app_init.sh`: it is purely the hook Localkit's installer adds. `/opt`
also holds `region` (`US`/`EU`) and `cloudDomain`.

## 1. Back up first (once, before the first install)

```sh
cat /opt/version                                   # note firmwareVer
pktool cfg dump /opt/user.conf /tmp/lkbak-user.json  # API servers, DNS, Wi-Fi, ids
pktool cfg dump /opt/dev.conf  /tmp/lkbak-dev.json   # model, identity
cd / && sha256sum opt/*.conf opt/version opt/region opt/cloudDomain opt/app.img tmp/lkbak-*.json
cd / && tar czf - opt/dev.conf opt/user.conf opt/version opt/region opt/cloudDomain opt/data tmp/lkbak-*.json | base64
cd / && tar czf - opt/app.img | base64             # stock app: ctrl, ca.crt, app_init.sh
rm -f /tmp/lkbak-*.json
```

Capture the base64 output locally, decode it, extract it, and check it against
the on-device `sha256sum` list. `/tmp` is RAM, so nothing is left behind. The
backup contains the Wi-Fi password and the device secret: keep it private and
never commit it.

## 2. Install

- **Use installer `w7h/2.0.0`.** The docs still link 1.0.0, which is broken:
  it contains unfilled `{{files.*}}` placeholders and deletes
  `/opt/app_init.sh` before failing. 2.0.0 stages everything in `/tmp/lk`,
  verifies it, and only then touches `/opt`; it ends with `reboot`.
- **Don't pipe it from the internet** (`wget … | sh`). It is served over plain
  HTTP with no checksums.
  1. Download the script and its `files/` locally.
  2. Read them and record their sha256.
  3. Serve them from a host on the LAN.
  4. Point the script's `URLS` at that host.
- **The script hardcodes EU endpoints.** It sets `apiServers` to
  `http://api-eu.petkt.com/6/`, and the DNS docs assume
  `*.iot-as-mqtt.eu-central-1.aliyuncs.com`. For a US unit, see upstream
  issue #82.
- **`ctrl-cert.sh` patches whichever CA you pass in** as long as its PEM, with
  CRLF line endings, is at most 1280 bytes. An EC P-256 CA fits easily. That is
  the route to trusting our own CA instead of the maintainer's.

## 3. Camera password

Raptor's RTSP server (`rsd`) reads `username` / `password` from the `[rtsp]`
section of `/opt/localkit/files/raptor.conf`. When they are empty there is no
authentication.

```sh
cp /opt/localkit/files/raptor.conf /opt/localkit/files/raptor.conf.bak
vi /opt/localkit/files/raptor.conf      # under [rtsp]: username = …  password = …  (no # ; quotes or spaces)
/opt/localkit/files/raptor.sh restart
```

Then set the same credentials in two places:

- **Localkit:** `CAMERA_RTSP_USER` / `CAMERA_RTSP_PASSWORD` (PR #75 on
  `local`).
- **Home Assistant:** the camera URL becomes
  `rtsp://user:pass@<ip>:8554/stream0`.

Don't use PR #75's "Configure RTSP (Telnet)" action: it stores the password in
the device's settings.

**Check:** `ffprobe -rtsp_transport tcp rtsp://user:pass@<ip>:8554/stream0`
should succeed, and the same URL without credentials should get `401`.

## 4. After a PetKit firmware update

The patched `ctrl` in `/opt/localkit/files` was built from the old
`/app/bin/ctrl`, and nothing detects the mismatch. Re-run the installer. If the
patched copy is missing, the stock `ctrl` runs and the device talks to the
PetKit cloud again.

## 5. Rollback (untested, but follows from the boot logic above)

1. `rm -f /opt/app_init.sh` and `rm -rf /opt/localkit`, so the stock
   `/app/script/app_init.sh` runs again.
2. Restore the `serverInfo` block (`apiServers`, `ipServers`, `dns`) from the
   backed-up `lkbak-user.json`:
   - `pktool cfg dump /opt/user.conf /tmp/cfg`;
   - edit the dump;
   - `pktool cfg save /tmp/cfg /opt/user.conf`.

   Change only those keys, because the rest of `user.conf` changes during
   normal use.
3. `reboot`, and remove the DNS overrides for the device.
