# Infrastructure monitoring

This directory contains host-side components used by the Home Assistant
infrastructure dashboard. Credentials must never be committed.

## Docker health publisher

The generic Docker publisher reports the actual Docker state and health-check
result for a named container. Deploy it as a systemd instance on each Docker
host:

- `docker-health-publisher@pi_hole.timer` on `192.168.100.99`

Jellyfin runs as a system service rather than in Docker, so `192.168.100.96` uses
`systemd-health-publisher@jellyfin.timer`, set up the same way from
`/etc/systemd-health-publisher/jellyfin.env`.

Copy the example environment file to
`/etc/docker-health-publisher/<service>.env`, then set the service name,
container name, MQTT credentials, and topic. A container without a Docker
health check reports its runtime state (for example, `running`) instead.

The Home Assistant dashboard deliberately uses template wrapper entities.
Before MQTT or the publisher is configured, those entities remain available
and display `Telemetry unavailable` rather than `Entity not found`.

## Network services containers

`network-services/compose.yaml` is the Compose file for Pi-hole and Caddy on
`192.168.100.99`, where it is `~/docker/docker-compose.yml`. wg-easy has its own file
(see below). The Caddyfile is not stored here because it holds the public hostname.

## WireGuard publisher

The publisher reads container and WireGuard runtime state locally on the
network-services Raspberry Pi and publishes one retained JSON document to:

```text
home/infrastructure/wireguard/status
```

Required host packages:

- Docker CLI
- WireGuard tools inside the configured container
- `jq`
- `mosquitto-clients`

Install the files:

```text
/usr/local/sbin/wireguard-health-publisher
/etc/systemd/system/wireguard-health-publisher.service
/etc/systemd/system/wireguard-health-publisher.timer
/etc/wireguard-health-publisher.env
/etc/wireguard-health-publisher.password
```

The environment and password files should be owned by `root:root` and use
mode `0600`. Enable the timer only after a manual service run publishes a
valid payload.

The publisher does not expose the Docker socket or WireGuard private keys over
the network. It publishes only container state, interface state, aggregate
peer count, handshake age, and aggregate traffic counters.

`WIREGUARD_CONTAINER` and `WIREGUARD_INTERFACE` select what to report. Set them to
`wg-easy` and `wg1`.

## WireGuard admin page (wg-easy)

`https://wg.lan` is where VPN devices are added, disabled, expired and deleted,
and where their QR codes are shown. It runs on `192.168.100.99` from
`~/docker/wg-easy`, behind the existing Caddy. Home Assistant only links to it and
holds no VPN keys, QR codes or passwords.

| Setting | Value |
| --- | --- |
| Container | `wg-easy` |
| Interface | `wg1` |
| Router port | UDP 51830 |
| Device addresses | `10.13.14.0/24` |

It replaced the `linuxserver/wireguard` container (`wg0`, UDP 51820), which was
removed on 21 December 2026.

The `internal_only` import in the `wg.lan` site is what keeps the admin page
private, because Caddy also serves a public site. Never remove it, and never
forward 51821.

### Set up

wg-easy needs a 64-bit OS (`dpkg --print-architecture` prints `arm64` or `amd64`).

1. Back up the Caddyfile.
2. Copy `wg-easy/compose.yaml` and `wg-easy/seed.sh` to `~/docker/wg-easy`. Check
   that `HOST` is the gateway of Caddy's network:
   `docker network inspect docker_proxy`.
3. Run `./seed.sh`, then `docker compose up -d`. The seed step moves wg-easy from
   its default port to 51830 before its first normal start.
4. Add `10.13.14.0/24` to `internal_only` in the Caddyfile, and add
   `wg-easy/Caddyfile.snippet`. Write to the existing file rather than replacing it,
   because Docker mounts that exact file. Run `caddy validate`, then `caddy reload`.
5. In Pi-hole, add the local DNS record `wg.lan` → `192.168.100.99`.
6. Open `https://wg.lan` straight away, because the first visitor creates the admin
   account. Enter the public hostname and port `51830`, then turn on two-factor
   sign-in.
7. Forward UDP 51830 to `192.168.100.99` on the router.

### Add or remove a device

1. Create one client per device, named after its owner and device. Set an expiry
   date for guests.
2. Open its QR code and scan it with the WireGuard app.
3. To cut a device off, disable or delete its client.

A QR code contains the device's private key, so anyone with a copy can join the
VPN. Scan it from the screen where possible. If an image leaks, delete the client
and create a new one.

**Children's devices:** Pi-hole applies their rules by VPN address. Before handing
over a new QR code, add the client's `10.13.14.x` address to the `kids` or
`kids-phone` group in Pi-hole. Otherwise the device is unfiltered by those rules.

### Back up and roll back

`~/docker/wg-easy/data` holds the admin account and every private key. Include it in
host backups and never commit it.

## Deployment status check

Use `infrastructure/tests/check-publisher-deployment-status.sh` on each target
host to verify that:

- scripts are copied to `/usr/local/sbin`
- unit templates are copied to `/etc/systemd/system`
- required environment files are present
- timers are both enabled and active

The checker requires `systemctl` and should run as `root`.

Examples:

```bash
# 192.168.100.99 (the default: Pi-hole and WireGuard)
./infrastructure/tests/check-publisher-deployment-status.sh

# 192.168.100.96
./infrastructure/tests/check-publisher-deployment-status.sh \
	--systemd-instance jellyfin

# WireGuard host only
./infrastructure/tests/check-publisher-deployment-status.sh --check-wireguard
```

If any check fails, the script exits with non-zero status and prints each
missing file or timer-state mismatch.

## Home Assistant UI execution

`packages/infrastructure.yaml` now exposes two clickable Home Assistant scripts
on the Local Services dashboard:

- `script.infrastructure_run_publisher_deployment_checks`
- `script.infrastructure_refresh_publisher_telemetry`

They appear under **Local Services > Services > Infrastructure Maintenance** in
`dashboards/local_services.yaml`.

Home Assistant has no login on the other hosts. Each button publishes a request to
`home/infrastructure/command`, and `infrastructure-command-listener` on each host
runs it and replies on `home/infrastructure/hosts/<name>/result`. The listener accepts
only two requests, and ignores anything else:

| Request | `192.168.100.96` (`jellyfin`) | `192.168.100.99` (`network_services`) |
| --- | --- | --- |
| `refresh` | runs `systemd-health-publisher@jellyfin` | runs `docker-health-publisher@pi_hole` and `wireguard-health-publisher` |
| `check` | checks the systemd publisher | checks the Docker and WireGuard publishers |

A notification then shows each host's reply, or says that a host did not answer
within a minute.

Install on each host:

| Repository file | Installed as |
| --- | --- |
| `infrastructure-command-listener.sh` | `/usr/local/sbin/infrastructure-command-listener` (mode `0755`) |
| `tests/check-publisher-deployment-status.sh` | `/usr/local/sbin/check-publisher-deployment-status` (mode `0755`) |
| `infrastructure-command-listener.service` | `/etc/systemd/system/` |
| `infrastructure-command-listener.env.example` | `/etc/infrastructure-command-listener.env` (mode `0600`), edited for the host |

Then run `systemctl daemon-reload` and
`systemctl enable --now infrastructure-command-listener`. If a button reports no
reply, run `journalctl -u infrastructure-command-listener` on that host.

An optional automation is also included:

- `automation.infrastructure_refresh_publishers_when_telemetry_missing`

When enabled via `input_boolean.infrastructure_auto_recover_publishers`, it
automatically runs the refresh script if telemetry is unavailable for five
minutes.
