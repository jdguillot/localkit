# Localkit - guide for coding agents

The single source of project instructions for any agent (Claude Code, Codex,
Gemini, Copilot, Cursor, ...). Tool-specific files (`CLAUDE.md`, `GEMINI.md`,
`.github/copilot-instructions.md`) only point here; put new guidance in this
file, not in them.

## What this is

A Laravel 13 + Filament 5 (Livewire 4) app that impersonates the PetKit cloud,
so PetKit devices run on the local network and show up in Home Assistant.

- Devices reach it through DNS overrides of PetKit's API hosts. Its HTTP API is
  `routes/api.php` under the `6/` prefix (`6/{deviceType}/dev_*`).
- They speak MQTT to **localkit-broker**, a separate repo
  (`dwyschka/localkit-broker`), which forwards to this app.
- Home Assistant gets everything through MQTT discovery on the user's own HA
  broker.
- Firmware patches and device installers are **not** in this repo. They are
  served from `tool.localkit.io`.

## This checkout and its branches

- **Remotes:** `origin` is the fork `jdguillot/localkit`; `upstream` is
  `dwyschka/localkit`. Upstream develops on **`beta`**. `main` is release 1.2.0
  and stale.
- **`local` is the branch that gets deployed.** It is upstream/beta plus the
  entries in `local-branches.txt` (upstream PRs and our own topic branches),
  rebuilt by `scripts/rebuild-local.sh`. Never commit work directly on `local`.
- **Our own changes go on a topic branch cut from `upstream/beta`.**
  - Keep one concern per commit, so each can go upstream as a PR.
  - Add the branch to `local-branches.txt`.
- **Stay mergeable with upstream.**
  - Don't reformat, reorder or "clean up" lines you aren't otherwise changing.
    `pint --dirty` (`fmt-php`) reformats *whole* modified files, and upstream
    files rarely pass Pint, so in an upstream file use `lint-php` and fix only
    your own lines; run `fmt-php` only on files you created.
  - Don't run `composer update` or `npm update`: lockfile churn conflicts with
    upstream.
- **Don't push to `upstream`, comment on upstream issues or PRs, or open PRs
  without the user asking.**
- **Commits are SSH-signed through 1Password.** If a commit fails with
  `failed to write commit object` / `user.signingKey`, the authorization prompt
  was dismissed: ask the user to approve it and retry. Never disable signing.

## Development environment

`flake.nix` provides a devenv shell (PHP 8.4, Composer, Node 22, ffmpeg,
mosquitto clients, sqlite, telnet, ripgrep, fd, ast-grep, jq, gh, shellcheck).

- **Enter it:** `direnv allow`, or
  `nix develop --no-pure-eval --override-input devenv-root "file+file://$PWD/.devenv/root"`.
  Run `menu` to list the commands.
- **Commands:**
  - `setup` installs the dependencies.
  - `tests` runs PHPUnit.
  - `fmt-php` / `lint-php` format or check the PHP files you changed (whole files).
  - `lint-sh` shellchecks the tracked scripts.
  - `mqtt-watch -h <host>` follows the MQTT traffic.
  - `rebuild-local` rebuilds the integration branch.
- **The flake only sees git-tracked files.** `git add` a new `.nix` file before
  evaluating.
- **Two tests already fail on upstream/beta:**
  - `ExampleTest::test_the_application_returns_a_successful_response`;
  - `W5ReportEchoTest::test_a_change_made_here_is_still_sent`.

  Compare against `upstream/beta` before blaming your change.

## Where things live

- **One folder per device:** `app/Petkit/Devices/<Model>/`, mapped from the
  type code in `app/Models/Device.php`. Codes: `t4` PuraMax, `t6` PurobotUltra,
  `t7` PurobotCrystal, `d3` FreshElement3, `d4` FreshElementSolo,
  `d4h` YumshareSolo, `d4sh` YumshareDual, `w7h` EversweetUltra. Each folder has:
  - `Configuration.php`: the device's state DTO, with `rules()`, `defaults()`,
    `casts()`, and the Home Assistant entities declared as PHP attributes on its
    properties;
  - `Device.php`: MQTT topic handlers, `propertyChange()` (pushes changed
    settings to the device), `toDeviceInfo()`, and the HA command handlers;
  - `UI.php`: the Filament admin form.
- **Bluetooth accessories:** `app/Petkit/BluetoothDevices/{W5,K3}`, relayed
  through a Wi-Fi device acting as a proxy.
- **Home Assistant:** entity classes are in `app/Homeassistant/`, and
  `BaseEntity::payload()` builds the discovery JSON. Commands come back through
  `php artisan localkit:homeassistant`, which subscribes to `localkit/#`, and
  `HomeassistantTopicService` dispatches them to methods marked
  `#[HomeassistantTopic('...')]`.
- **Jobs:** `app/Jobs/` holds the MQTT commands sent to devices.
- **Cameras:** the device serves RTSP itself (raptor, `:8554/stream0`).
  `app/Management/Rtsp.php` builds the URLs, and ffmpeg makes thumbnails and
  the live view.
- **Object storage emulation:** `ObjectStorageController` and
  `DeviceObjectStorage`, backed by Garage S3.
- **Startup scripts:** `entrypoint.d/` runs at container start. `05-` creates
  the per-install `APP_KEY`.

## Pitfalls already paid for

- **`BinarySensor` declares `payloadOn`/`payloadOff` as `?string`.** PHP turns
  `true` into `"1"` and `false` into `""`, while an HA template renders JSON
  booleans as `True`/`False`. The entity then sits at `unknown` forever. Use
  `'1'`/`'0'` with a template like
  `{{ '1' if value_json.states.x else '0' }}`. `HASwitch` accepts real booleans.
- **Never store secrets in a device's `configuration['settings']`.** Settings
  are sent to the device (`toDeviceInfo()`, `propertyChange()`) and published
  to Home Assistant.
- **`DeviceConfigurationIntegrityTest` fails if `rules()`/`defaults()`/`casts()`
  has a key with no matching property.** Keep all three in step with the
  properties.
- **Device API routes have no auth by design:** devices can't authenticate.
  Don't add auth there; protect the admin and media routes instead.
- **zsh doesn't word-split unquoted `$vars`.** In shell loops, iterate with
  `while read` rather than `for x in $list`.

## Known security gaps (don't widen them)

- The broker accepts any client with no ACLs, and its aedes version has a
  reported remote crash. Fixing that is planned on a fork of the broker repo.
- On the W7H, the RTSP stream has no password by default, and root telnet uses
  the published password `while(&P`.
- Devices trust the maintainer's "Sensou" CA, and the TLS keys in `certs/` are
  public. Planned: our own CA, patched in with the installer's `ctrl-cert.sh`.
- Uploads to `oci/p/{token}/...` don't check the token yet.
- Installers and firmware come over plain HTTP from `tool.localkit.io`, without
  signatures.

## Skills

Task playbooks live in `.agents/skills/<name>/SKILL.md`. `.claude/skills` links
there.

- `upstream-sync`: refresh `local` from upstream, track PRs and forks.
- `ha-entities`: add or fix a Home Assistant entity on a device.
- `petkit-device-ops`: work on a device over telnet (backups, installer, RTSP
  password, rollback).
