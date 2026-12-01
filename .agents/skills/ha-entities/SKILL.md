---
name: ha-entities
description: Add, fix or debug a Home Assistant entity (sensor, binary sensor, switch, select, number, button) on a Localkit device, e.g. an Eversweet Ultra entity stuck at unknown or a control that does nothing. Use for any change to what a device exposes in Home Assistant.
---

# Home Assistant entities

## How an entity flows

1. **Declared:** a PHP attribute on a property of
   `app/Petkit/Devices/<Model>/Configuration.php` (`#[Sensor(...)]`,
   `#[BinarySensor(...)]`, `#[HASwitch(...)]`, `#[Select(...)]`, `#[Number(...)]`,
   `#[Button(...)]`). The classes are in `app/Homeassistant/`.
2. **Discovered:** `BaseEntity::payload()` turns the attribute into discovery
   JSON.
   - `state_topic` is `~`, the device topic, which carries the device JSON
     (`settings`, `states`, ...).
   - `unique_id` is `<serial>_<technicalName>`.
   - `command_topic` is `<device topic>/<commandTopic>`.
3. **State:** `valueTemplate` reads from that JSON, e.g.
   `{{ value_json.settings.camera }}` or `{{ value_json.states.cwtInstall }}`.
   The value comes from the device's MQTT reports, parsed in `Device.php`.
4. **Commands:** HA publishes `commandTemplate` to the command topic.
   - `php artisan localkit:homeassistant` subscribes to `localkit/#`, replaces
     `True`/`False` with `true`/`false`, and `HomeassistantTopicService` calls
     the `Device.php` method marked `#[HomeassistantTopic('<commandTopic>')]`.
   - For the W7H that is `settings()` for `setting/set`, then
     `propertyChange()`, and `action()` for `action/start`.

## Typing traps

- **`BinarySensor::$payloadOn`/`$payloadOff` are `?string`.** `true` becomes
  `"1"` and `false` becomes `""`, but HA renders a JSON boolean as `True`/`False`,
  so nothing matches and the entity stays `unknown`. Make both sides explicit
  strings:

  ```php
  valueTemplate: "{{ '1' if value_json.states.flag else '0' }}",
  payloadOn: '1',
  payloadOff: '0',
  ```

- **`HASwitch` takes `string|int|bool`, and booleans work there.** The existing
  W7H switches use `payloadOn: true` with `stateOn: true`.
- **A new property needs matching entries in `rules()`, `defaults()` and
  `casts()`** with the identical key. `DeviceConfigurationIntegrityTest` fails
  on a key without a property.
- **Don't put secrets in `settings`.** They are sent to the device and published
  to HA.

## Finding the device's real field

Field names come from the device's own MQTT payloads. Watch them rather than
guessing:

```sh
mqtt-watch -h <broker-ip>          # the HA broker shows localkit/... state and homeassistant/... discovery
```

In the admin UI, a device's **Debug mode** logs its HTTP requests per device
under `storage/logs`, and the Logs page shows them. Unhandled MQTT topics land
in `storage/logs/localkit_unknown_topics.log`.

## Verify

- `tests --filter DeviceConfigurationIntegrityTest`, then the full `tests`.
- **On the real device:**
  1. Restart the `localkit-homeassistant` service from the admin UI's Services
     page, or the container, so discovery is republished. Discovery messages are
     retained; an entity removed from code needs its retained config topic
     cleared on the HA broker (`mosquitto_pub -r -n -t <config topic>`).
  2. Watch with `mqtt-watch`.
  3. Check the entity in HA: state changes, and the command round-trips.
- **Upstream fit:** keep the change to the one device and the one entity, so it
  stays a clean upstream PR.
