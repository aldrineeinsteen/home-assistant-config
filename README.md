# Home Assistant configuration

Version-controlled configuration for the Home Assistant instance at `ha.lan`.
The initial export was taken from Home Assistant 2026.7.2 on 21 July 2026.

## Tracked

- `configuration.yaml`
- `automations.yaml`
- `scripts.yaml`
- `scenes.yaml`
- `packages/heating.yaml` for reproducible heating settings
- `packages/household.yaml` for portable household, weather, and room templates
- `packages/garden.yaml` for Ring motion policy and temporary pause controls
- `packages/energy_tariffs.yaml` for tariff template sensors
- `dashboards/*.yaml` for the exported Lovelace dashboards
- `hacs/installed.yaml` for the sanitized HACS extension inventory
- `inventory/live-instance.yaml` for the sanitized server coverage audit
- `DEPLOYMENT.md` for the non-destructive application and rollback procedure
- `themes/` as an empty, clean-install-safe target for the configured theme include
- reusable Home Assistant blueprints

## Deliberately excluded

Secrets, `.storage`, databases, logs, backups, caches, SSL material, generated
media, and downloaded custom-component source are ignored. Never add
`secrets.yaml` or files from `.storage` to Git.

The Raspberry Pi currently uses these UI-managed custom integrations, recorded
with repositories and versions in `hacs/installed.yaml`:

- Bambu Lab 2.2.22
- HACS 2.0.5
- Octopus Energy 18.3.3
- OpenMediaVault 0.0.0

Install or update those integrations through HACS/Home Assistant rather than
vendoring their generated files in this repository. HACS runtime files under
`.storage` are intentionally excluded because they are generated, contain
machine-specific state, and are not a portable backup format.

The Bambu Lab integration also registers its bundled card module at
`/bambu_lab/ha-bambu-lab-cards.js?v=2.6.51`. The resource is recorded in the
inventory but remains managed by HACS. No custom HACS repositories were present
at the 22 July 2026 audit.

## Live-instance coverage

The read-only 22 July 2026 audit is recorded in
`inventory/live-instance.yaml`. It covers every live top-level YAML file and
blueprint, all four dashboards, configured integration domains, custom
integrations and their versions, Lovelace resources, and installed add-ons.

The repository deliberately does not duplicate UI-managed credentials,
pairings, users, devices, entity registries, zones, add-on configuration, or
runtime state. Those features are represented as a sanitized restoration
checklist and must be retained through a Home Assistant backup or recreated
through the UI. This distinction prevents the repository from becoming a
sensitive and unreliable copy of `.storage`.

## Dashboards

Nine YAML dashboards are registered in `configuration.yaml`. The original four
(Home, Devices, Energy and Map) were exported through Home Assistant's read-only
dashboard editor.

Open to everyone:

- `dashboards/overview.yaml` — Home, shown in the sidebar. The top row is Home,
  Heating Overview (with the average for each floor) and Security. Below it, Rooms
  Overview has one column per room: temperature, current target, whether the room
  is asking for heat, and +/− buttons for its day target.
- `dashboards/chris.yaml` (`repo-chris`) and `dashboards/keona.yaml`
  (`repo-keona`) — a personal dashboard for one room: temperature, day and night
  targets, wake time, and a 30 or 60 minute boost. Each person makes theirs the
  page they land on, while signed in as themselves, under Profile > Appearance >
  Dashboard.

Administrators only:

- `dashboards/controls.yaml` (`repo-controls`) — Controls: house-wide heating, hot
  water, room boosts, and automations.
- `dashboards/heating_monitor.yaml` — Heating Monitor.
- `dashboards/devices.yaml` — Devices.
- `dashboards/local_services.yaml` — Local Services. Its Manage VPN and QR Codes
  button opens the wg-easy admin page at `https://wg.lan`, which has its own login
  (see `infrastructure/README.md`).
- `dashboards/energy.yaml` (`dashboard-energy`) — Energy.
- `dashboards/map.yaml` — Map, hidden from the sidebar.

Administrator-only dashboards hide controls; they do not block them. Home Assistant
lets every user control every entity, so these are not a security boundary.

`repo-overview` is titled Home. The original storage-mode
dashboards remain available for rollback; the user's frontend preference makes
Home the default and hides the old Overview shortcut. The Map dashboard's
`strategy: map` definition remains auto-generated from the entities available
on each installation.

The repository keeps a current map of the known-good entity IDs used by the
critical dashboards in `inventory/known-good-entity-map.yaml` so the Home,
Heating Monitor, Local Services, and Energy dashboards remain stable across
reboots and device renames.

Open the first view at `/repo-overview/0`, `/repo-devices/0`,
`/dashboard-energy/0`, or `/repo-map/0`. On this Home Assistant version, the bare
dashboard path (for example `/repo-overview`) does not redirect to its first
view and returns 404 even though the dashboard is registered correctly.

Only portable dashboard definitions and their non-secret metadata are tracked.
The source `.storage` files, browser state, credentials, and runtime state were
not copied. Lovelace resources remain in storage mode so HACS can manage any
future frontend resources independently of these dashboard files.

## Reusable variables

Home Assistant packages are enabled from `configuration.yaml`. All adjustable
heating targets, cutoffs, frost/setback values, and demand hysteresis live in
`packages/heating.yaml`. Energy tariff sensors are kept separately in
`packages/energy_tariffs.yaml`; household, room-temperature, weather, and
availability templates live in `packages/household.yaml`.

Every heating `input_number` has an explicit `initial` value, so a clean
installation starts with the captured Raspberry Pi settings instead of
depending on runtime state. Home Assistant normally restores an `input_number`
without `initial` from its previous state; none of the heating number helpers
use that behavior. Changes made from the UI remain effective until the next
Home Assistant restart, when the version-controlled YAML default is applied
again.

The defaults are listed under "Heating modes" below. Each room has a day and a
night target, and every target is limited by one maximum (22°C).

## Garden motion lighting

Ring's native Motion-Activated Lights setting must remain off so Home Assistant
can own the garden floodlight behavior. The Ring Motion Mode Manager enables
camera motion detection from 21:00 to 05:00, while
`timer.garden_motion_pause` temporarily overrides that policy. Presence does
not affect the Garden night schedule.

`input_boolean.garden_automation_enabled` is the dashboard master control.
Turning it off suspends the Garden time/presence policy and pause controls,
cancels any attempt to re-enable Garden motion, and sends motion-off and
light-off commands. Turning it on reapplies the normal policy immediately.

Select 30, 60, or 120 minutes with
`input_select.garden_motion_pause_duration`, then run
`script.garden_pause_motion`. While the timer is active, garden motion
detection and the floodlight are off. When the timer finishes—or
`script.garden_resume_motion` is run—the normal time policy is reapplied
automatically.

`automation.garden_motion_light` listens to `event.garden_motion` between
21:00 and 05:00. Each motion event turns `light.garden_light` on for two
minutes; additional motion restarts the two-minute delay. At 05:00, when a
pause starts, or when the master control is turned off, Home Assistant sends
motion-off and light-off commands.

Ring communication is cloud-based. Motion events use Ring's real-time event
service, while light commands and state updates can be delayed or fail when
the camera's network connection is poor.

## Hot water

`packages/hot_water.yaml` keeps Hive hot water separate from the space-heating
policy. It uses the existing `water_heater.living_room_hive_control` entity and creates no
new input helpers or timers.

The weekly schedule is on from 04:30 to 07:30 on weekdays, 04:30 to 10:00 at
weekends, and 17:30 to 18:15 every day. At every other time Home Assistant
turns the water heater off. The schedule is also applied on Home Assistant
startup, so a restart cannot leave hot water permanently on.

The Heating Controls view on the Controls dashboard offers 30-, 60-, and 120-minute Hive
boosts plus a cancel action. Hive tracks the timed boost and returns to the
current water-heater mode when it expires; the weekly schedule remains
responsible for the normal on/off windows.

## Hive Hub recovery

`packages/hive_hub.yaml` owns Hive Hub health and recovery. It combines the
existing hub connectivity, smart-plug, heating, and hot-water entities into a
single health state shown on the Local Services dashboard. A sustained failure
of ten minutes triggers a guarded power cycle, with a six-hour cooldown between
attempts. The same restart script is available as a manual dashboard action.

The cloud status is Hive's own `binary_sensor.master_bedroom_hive_hub_hive_hub_status`. The
physical bridge is independently represented by `climate.hive_control`, which
Home Assistant registers beneath the HomeKit Controller device
`Hive Bridge (IJA-603)`, model `NANO3` by Hive. Recovery is triggered by that
physical control becoming unavailable for ten minutes. Startup also begins a
ten-minute observation window so a bridge that was already unavailable before
Home Assistant loaded is handled. The bridge state, plug state, and cooldown
are rechecked after that window before power can be cycled. The template health
sensor summarizes physical availability, cloud status, plug power, and control
availability for display; it is not the recovery trigger.

There is no scheduled Hive Hub plug restart. If the plug is deliberately off,
automatic recovery does not turn it back on.

### Reading the Hive Hub Health card

The Local Services card deliberately separates operating mode from
connectivity. In particular, `Physical Bridge Control: Off` is not a fault: it
means the Hive heating controller is in its normal HVAC `off` mode. A failed
bridge is shown as `Unavailable`, while the separate `Physical Bridge
Available` row changes to `Off`.

| Dashboard row | Meaning |
| --- | --- |
| Service Health | Aggregate result from hub power, Hive cloud connectivity, physical bridge availability, and hot-water control availability. `Healthy` means every required signal is currently available. |
| Hive Cloud Connected | Hive's integration-provided cloud/hub connectivity signal. `Connected` confirms the Hive service currently reports the hub online, but it is not used alone as proof that the physical bridge is responsive. |
| Physical Bridge Control | Live `climate.hive_control` operating mode and its current temperature. `Off` means the heating control is idle; `Unavailable` or `Unknown` indicates a connectivity problem. |
| Physical Bridge Available | A simplified availability check for the physical Hive Bridge control. `On` means Home Assistant can currently communicate with it. This is the primary automatic-recovery signal. |
| Hub Power | Direct control of the smart plug powering the Hive Hub. Turning this off manually intentionally prevents automatic recovery from turning it back on. |
| Hub Plug Load | The plug's measured instantaneous power draw in watts. A non-zero value confirms electrical consumption but is diagnostic evidence rather than the recovery trigger. |
| Minutes Since Last Restart | Minutes since the guarded restart script last ran, whether started manually or automatically. It is also the basis of the six-hour restart cooldown. |
| Automatic Recovery | Enables or disables recovery after a sustained physical-bridge failure. It checks every ten minutes while the bridge is unavailable, but the six-hour cooldown prevents repeated plug cycles. It does not create a scheduled restart while the bridge is healthy. |
| Restart Hub Now | Runs the same guarded power-cycle script manually: verify off, wait one minute, restore power, and then wait for Hive controls to recover. |

For example, a card showing `Service Health: Healthy`, `Hive Cloud Connected:
Connected`, `Physical Bridge Control: Off`, and `Physical Bridge Available: On`
describes a healthy, reachable bridge whose heating output is currently idle.
The temperature beneath `Physical Bridge Control` is its current room reading,
not an error or a hot-water temperature.

## Heating modes

`sensor.heating_effective_mode` exposes the active mode, and
`sensor.heating_effective_mode_reason` explains why it was selected. Mode
priority is:

1. Manual `Off`: every room is held at the 10°C frost target.
2. An active whole-home `Boost`: 22°C.
3. Manual `Holiday`: every room is held at the 10°C frost target.
4. Automatic `Away` when stable household presence is off: 16°C.
5. `Mild`, when it is mild outside: each room's night target, all day.
6. `Sleep` from 22:00: each room's night target.
7. `Morning`, while some rooms have started their warm-up and others have not.
8. Automatic `Home` at all other times: each room's day target.

| Room | Day | Night | Ready by | Valves |
| --- | --- | --- | --- | --- |
| Living room (main thermostat) | 20°C | 17°C | 06:00 | 1 |
| Dining Room | 21°C | 17°C | 06:00 | 1 |
| Kitchen | 19°C | 16°C | 05:00 | 1 |
| Utility Room | 17°C | 16°C | 06:00 | 1 |
| Master Bedroom | 19°C | 17°C | 05:00 | 3 |
| Chris room | 20°C | 18°C | 05:00 | 1 |
| Keona room | 20°C | 18°C | 06:00 | 2 |

The `input_select.heating_manual_mode` options are `Auto`, `Holiday`, and `Off`.
It intentionally has no `initial` value, so Home Assistant restores Holiday or
Off after a restart until it is explicitly returned to Auto with
`script.heating_clear_manual_mode`. **Check it is `Auto` before enabling control,
otherwise every room is set to the frost target.**

Presence is stabilized before it affects heating: arrival must remain true for
2 minutes and departure for 10 minutes. Both delays are adjustable helpers.

## Morning warm-up

Each room has its own wake time, `input_datetime.heating_wake_<room>`, and aims to
be at its day target by then. `sensor.heating_<room>_warm_up_start` shows when the
next warm-up starts:

- A room starts 20 minutes early for each degree it is short of its day target,
  up to 60 minutes. At 18°C, a room with a 20°C target starts 40 minutes early.
- A room already at its target has no early start, so it costs nothing extra.
- Once a warm-up starts it stays on, even as the room warms.
- There is no warm-up when nobody is home, or in Holiday or Off.

`input_number.heating_weekend_lie_in_minutes` moves every wake time later on
Saturday and Sunday (default 0). Setting the longest warm-up to 0 makes rooms
start at their wake time. Wake times must be between 01:00 and 10:00, because
`schedule.heating_weekly_mode` ends night targets at 10:00 at the latest. The
minutes per degree are an estimate: adjust them after watching a few cold
mornings. Hot water keeps its own schedule in `packages/hot_water.yaml`.

## Boiler and Heat on Demand

Hive's Heat on Demand fires the boiler when a room's valve asks for heat. It does
this by raising the main thermostat to about 27°C until the room is satisfied.
Home Assistant does not use the thermostat as a boiler switch. It only sets room
targets, so the two cannot fight and heating continues if Home Assistant is down.

In the nine days to 16 December 2026 the boiler was called for 123 hours, and for
117 of those the Dining Room (then set to 25°C) was the only room asking. Room
targets are therefore the main cost control.

Home Assistant cannot switch Heat on Demand on or off. Hive's cloud rejects the
command (`HiveApiError`, tested on 16 December 2026, see
[Pyhass/Hive-Custom-Component#204](https://github.com/Pyhass/Hive-Custom-Component/issues/204)).
In mild weather the rooms move to their lower night targets instead, so their
valves rarely ask for heat. This is the `Mild` mode: it starts at 13°C outside
(`input_number.heating_outside_cutoff`) and ends at 11°C
(`input_number.heating_outside_resume_cutoff`). Boosts still work. There is no
morning warm-up on a mild morning. If the outside temperature is unknown, normal
targets apply.

The state of `switch.living_room_hive_control_heat_on_demand` shows whether a
boost is running **now**. It does not show whether the feature is enabled, so do
not use it as a setting. `sensor.heating_heat_on_demand_status` gives the plain
status.

## Room targets and boosts

`automation.heating_room_target_manager` sends a target only when something
changes: the schedule, the mode, a target helper, the end of a boost, a valve
coming back online, or control being enabled. It also re-sends every target five
minutes after a restart. A small manual change at a valve therefore lasts until
the next change. A valve left above the maximum (22°C) for two hours is returned
to its target. The living room thermostat is excluded from that rule because Heat
on Demand raises it. A valve someone has switched off is left off.

`script.heating_boost_room` boosts one room for 15 to 120 minutes at up to 22°C.
Hive runs and ends the boost. If the Hive cloud is unavailable, the local valves
are raised and the room's timer restores them. `script.heating_cancel_room_boost`
ends it early. Hive can fail to cancel a valve boost
([Pyhass/Pyhive#189](https://github.com/Pyhass/Pyhive/issues/189)), so the script
waits for Hive to confirm and raises a notification if it does not. The boost
then ends by itself or can be cancelled in the Hive app.
`script.heating_start_boost` boosts the whole home for 60 minutes.

`input_boolean.heating_policy_control_enabled` gates every command. It defaults
to off on a clean installation, so the configuration can be inspected first.

## Heating monitoring

- `binary_sensor.heating_boiler_calling`: Hive is calling the boiler.
- `binary_sensor.heating_<room>_demand`: that room's own valve is asking.
- `sensor.heating_active_zones`: the rooms asking now.
- `sensor.heating_actual_on_time_last_24_hours` and
  `sensor.heating_<room>_on_time_last_24_hours`: hours in the last day.
- `input_text.heating_last_demand_source`: rooms asking at the last boiler call.

Home Assistant raises a notification when the boiler is called for more than 6
hours in 24, when a room above 23°C is still asking for heat for 30 minutes, and
when a valve does not confirm a target after one retry. Upstairs rooms are often
warm because heat rises, so warmth alone does not trigger an alert.

Household presence includes Aldrine, Evangeline, Chris, and Keona.

## Workflow

1. Edit configuration on a branch.
2. Open a pull request; GitHub Actions checks all tracked YAML.
3. Follow `DEPLOYMENT.md` to back up the instance, update the checkout, install
   the small repository bootstrap, check the configuration, restart in shadow
   mode, and enable heating only after verification. Never replace `/config`
   wholesale.

The repository intentionally contains entity IDs and household automation
names because they are required by the configuration. Keep the repository
private unless those identifiers are acceptable to publish.
