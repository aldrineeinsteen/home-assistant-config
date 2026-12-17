#!/usr/bin/env bash
# First start only. wg-easy opens its default port, 51820, before setup, and the
# older VPN already uses that port. Create the database on an isolated network,
# move it to the new port, then start normally with: docker compose up -d
set -euo pipefail

cd "$(dirname "$0")"
port="${1:-51830}"
name=wg-easy-seed

if [[ ! "${port}" =~ ^[0-9]+$ ]]; then
  echo "Port must be a number: ${port}" >&2
  exit 1
fi
if sudo test -e data/wg-easy.db; then
  echo "data/wg-easy.db already exists; nothing to seed." >&2
  exit 1
fi

mkdir -p data
chmod 700 data
trap 'docker rm -f "${name}" >/dev/null 2>&1 || true' EXIT

image="$(docker compose config --images)"
docker run -d --name "${name}" --network bridge \
  --cap-add NET_ADMIN --cap-add SYS_MODULE \
  -e HOST=127.0.0.1 -e WG_INTERFACE=wg1 -e DISABLE_IPV6=true \
  -e INIT_ENABLED=true -e INIT_DNS=192.168.100.99 \
  -e INIT_IPV4_CIDR=10.13.14.0/24 -e INIT_IPV6_CIDR=fdcc:ad94:bacf:61a4::/112 \
  -e INIT_ALLOWED_IPS=0.0.0.0/0 \
  -v "${PWD}/data:/etc/wireguard" -v /lib/modules:/lib/modules:ro \
  "${image}" /usr/bin/dumb-init sh -c \
  'ln -sf /usr/sbin/iptables-nft /usr/sbin/iptables && exec node server/index.mjs' \
  >/dev/null

for _ in $(seq 30); do
  if docker exec "${name}" wg show wg1 >/dev/null 2>&1; then
    break
  fi
  sleep 2
done
docker exec "${name}" wg show wg1 >/dev/null

docker exec -w /app/server -e SEED_PORT="${port}" "${name}" node -e '
  const db = new (require("libsql"))("/etc/wireguard/wg-easy.db");
  const port = Number(process.env.SEED_PORT);
  db.prepare("UPDATE interfaces_table SET port = ?").run(port);
  db.prepare("UPDATE user_configs_table SET port = ?").run(port);
  console.log(db.prepare("SELECT name, device, port, ipv4_cidr FROM interfaces_table").all());
'
docker stop "${name}" >/dev/null
echo "Seeded. Start with: docker compose up -d"
