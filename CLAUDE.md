# CLAUDE.md

Guidance for Claude Code when working in this repository.

## What this repo is

Version-controlled configuration for the Home Assistant instance at `ha.lan`
(Raspberry Pi, HA version in `.HA_VERSION`). The repo is checked out on the host
at `/config/repos/home-assistant-config`. The live `/config/configuration.yaml`
is a copy of this repo's `configuration.yaml`, which is a small bootstrap that
`!include`s everything else from that checkout path.

UI-managed state (`/config/.storage`: users, auth, people, zones, devices,
entity registry, integration credentials, dashboard registrations made in the
UI) is **never** stored here. It is recorded only as a sanitized checklist
in `inventory/live-instance.yaml`.

## Layout

| Path | Purpose |
| --- | --- |
| `configuration.yaml` | Bootstrap: `default_config`, packages, themes, YAML dashboards, includes. All paths are prefixed `repos/home-assistant-config/`. |
| `packages/*.yaml` | Feature packages (heating, hot water, garden, household, Hive hub, energy tariffs, infrastructure, OMV). Helpers, templates and scripts live here. |
| `automations.yaml` / `scripts.yaml` / `scenes.yaml` | Top-level includes. Automations need a stable unique `id`. |
| `dashboards/*.yaml` | YAML-mode Lovelace dashboards, registered in `configuration.yaml` under `lovelace.dashboards`. |
| `inventory/known-good-entity-map.yaml` | Canonical entity IDs used by the critical dashboards. Update only after verifying in the live instance. |
| `inventory/live-instance.yaml` | Sanitized audit of the live instance and its UI-managed state categories. |
| `hacs/installed.yaml` | HACS integrations and versions. Install via HACS, never vendor the source. |
| `infrastructure/` | Host-side health publishers, the MQTT command listener, Compose files for `192.168.100.99`, shell tests. |
| `docs/` | Local-only documents, ignored by Git. |
| `addons/` | Local add-on (`bounded_router_syslog`). |
| `DEPLOYMENT.md` | The only supported way to apply changes to the live instance (staged, with shadow mode and rollback). |

## Commands

```sh
python3 scripts/validate_ha_yaml.py          # YAML parse with HA tags (!include, !secret, ...)
yamllint --config-file .yamllint .           # style
pre-commit run --all-files                   # runs the validator
```

CI (`.github/workflows/validate.yml`) runs both validators and fails if
`secrets.yaml`, `.storage/`, the database, logs or `.omv_cookies.json` are tracked.
These only check syntax. They do **not** run `ha core check`, so entity IDs,
service names and template logic are not verified until the host check.

## Rules

- **Never commit secrets or runtime state**: `secrets.yaml`, `.storage/`,
  `home-assistant_v2.db`, logs, backups, SSL material, HACS-downloaded source.
  Use `!secret` for credentials.
- **Never edit the live `/config` wholesale.** Changes reach the host only
  through `git pull --ff-only` on the checkout plus the `DEPLOYMENT.md` stages.
- **New YAML dashboards** must be added to `configuration.yaml`
  (`lovelace.dashboards`) with `mode: yaml`, a `repos/home-assistant-config/`
  filename, and an explicit `require_admin`. The dashboard key must contain a hyphen.
- **New packages** are picked up automatically by `!include_dir_named`. The file
  name becomes the package name, so keep it unique and snake_case.
- **Entity IDs**: don't guess. Check `inventory/known-good-entity-map.yaml` or
  ask. Templates must handle `unknown`/`unavailable` and must not fall back to
  a made-up `0` (see heating sensors for the pattern).
- **Heating safety**: physical Hive/TRV commands are gated by
  `input_boolean.heating_policy_control_enabled`. Keep that gate in any new
  heating automation. Changes to heating policy or entity mappings need the
  shadow-mode check in `DEPLOYMENT.md` before control is re-enabled.
- **People/users** are UI-managed. Reference `person.*` entities, but create or
  rename users only in the HA UI, then update the presence templates in
  `packages/household.yaml`, the entity map and the README.
- Keep `README.md` in step with behaviour changes (heating modes, boiler
  policy, dashboards) and `DEPLOYMENT.md` in step with deployment steps.
- Branch flow: `feature/*` → `develop` → `main`. Don't push to `main` directly.

## Success criteria: seamless config management

Work in this repo is done when all of the following that apply hold.

### 1. Home Assistant configuration

- [ ] `python3 scripts/validate_ha_yaml.py` and `yamllint` pass locally and in CI.
- [ ] `ha core check` passes on the host before any restart (see `DEPLOYMENT.md`, Stage 2).
- [ ] After restart, logs show no missing-entity or template errors for changed packages.
- [ ] A fresh clone plus `secrets.yaml` plus a HA backup of `.storage` reproduces the
      instance. Nothing YAML-configurable exists only on the live host.
- [ ] Each change can be rolled back from the file copies in `/config/.rollback/<date>/`
      without a full backup restore.
- [ ] Automations have stable unique `id`s and appear exactly once (no duplicates
      of legacy UI automations).
- [ ] Physical control features (heating, TRVs, lights) have an enable gate and
      fail safe when a source sensor is `unavailable`.

### 2. Dashboards

- [ ] Every dashboard in `dashboards/` is registered in `configuration.yaml` and
      loads without "entity not available" cards on the live instance.
- [ ] Every entity a critical dashboard uses is listed in
      `inventory/known-good-entity-map.yaml`, and the list matches the YAML.
- [ ] No dashboard is edited in the UI. YAML-mode dashboards are the source of
      truth, and UI-mode dashboards are either migrated to YAML or listed as
      UI-managed in `inventory/live-instance.yaml`.
- [ ] Dashboard paths and counts in `README.md` and `DEPLOYMENT.md` match
      `configuration.yaml`.
- [ ] Controls on dashboards call scripts or helpers in packages rather than
      inline service sequences, so the behaviour can be tested and reused.

### 3. Users and access

- [ ] Users, auth and people stay UI-managed and are never committed. The repo holds
      only `person.*` entity references.
- [ ] Every person used by presence logic (`packages/household.yaml`) exists in the
      entity map and on the Home dashboard, or is deliberately left out.
- [ ] Each dashboard sets `require_admin` on purpose: household dashboards
      (Home, Chris, Keona) are `false`, while control and system dashboards (Controls,
      Heating Monitor, Devices, Local Services, Energy, Repository Map) are `true`.
- [ ] Adding or removing a household member is a documented, single checklist
      (UI user + person → household presence templates → entity map → dashboards → README).
- [ ] Non-admin users cannot reach controls that send physical heating commands
      or change infrastructure.

## Known drift to fix

- The energy dashboard key is `dashboard-energy`, which breaks the `repo-` prefix
  convention.
- `inventory/live-instance.yaml` was last audited on 2026-07-22 and lists four dashboards.
- The Home dashboard shows two of the four household `person.*` entities used by presence.
