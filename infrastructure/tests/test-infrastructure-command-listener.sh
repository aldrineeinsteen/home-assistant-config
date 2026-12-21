#!/usr/bin/env bash
# Runs the listener against fake MQTT and systemd commands.
set -euo pipefail

here="$(cd "$(dirname "$0")" && pwd)"
work="$(mktemp -d)"
trap 'rm -rf "${work}"' EXIT
mkdir "${work}/bin" "${work}/run"
printf 'secret-password' >"${work}/password"

fake() { printf '#!/usr/bin/env bash\n%s\n' "$2" >"${work}/bin/$1"; chmod +x "${work}/bin/$1"; }
fake mosquitto_sub 'echo "sub $*" >>"$WORK/args"; cat "$WORK/messages"'
fake mosquitto_pub 'echo "pub $*" >>"$WORK/args"; while (( $# )); do [[ $1 == -m ]] && echo "$2" >>"$WORK/replies"; shift; done'
fake systemctl 'echo "$*" >>"$WORK/systemctl"; [[ -z "${FAIL_UNITS:-}" ]] || { echo "Unit not found."; exit 5; }'
fake checker 'echo "$*" >>"$WORK/checker"; echo "OK   one"; [[ -z "${FAIL_CHECK:-}" ]] || { echo "FAIL timer off"; exit 1; }'
fake date 'echo 2026-12-21T00:00:00+00:00'

run() {
  rm -f "${work}"/{replies,systemctl,checker,args}
  touch "${work}"/{replies,systemctl,checker}
  printf '%s\n' "$1" >"${work}/messages"
  shift
  env PATH="${work}/bin:${PATH}" WORK="${work}" NODE_NAME=jellyfin \
    REFRESH_UNITS='a.service b.service' CHECK_ARGS='--systemd-instance jellyfin' \
    CHECK_SCRIPT="${work}/bin/checker" MQTT_HOST=broker MQTT_USERNAME=user \
    MQTT_PASSWORD_FILE="${work}/password" RUNTIME_DIRECTORY="${work}/run" "$@" \
    bash "${here}/../infrastructure-command-listener.sh" >/dev/null
}
expect() { [[ "$2" == "$3" ]] || { printf 'FAIL %s\n  want: %s\n  got:  %s\n' "$1" "$3" "$2" >&2; exit 1; }; }
reply() { jq -r "$1" "${work}/replies"; }

run 'refresh 101'
expect 'refresh starts the units' "$(<"${work}/systemctl")" 'start a.service b.service'
expect 'refresh reply' "$(reply '"\(.node) \(.command) \(.id) \(.result)"')" 'jellyfin refresh 101 ok'
expect 'retained requests are skipped' "$(grep -c '^sub -R ' "${work}/args")" 1
expect 'password is not an argument' "$(grep -c secret-password "${work}/args" || true)" 0
expect 'password is in the client file' "$(grep -c -- '-P secret-password' "${work}/run/mosquitto_sub")" 1

run 'refresh 102' FAIL_UNITS=1
expect 'failed refresh is reported' "$(reply '"\(.result) \(.detail)"')" 'failed Unit not found.'

run 'check 103'
expect 'check arguments' "$(<"${work}/checker")" '--systemd-instance jellyfin'
expect 'check reply' "$(reply '"\(.result) \(.detail)"')" 'ok 1 checks passed'

run 'check 104' FAIL_CHECK=1
expect 'failed check is reported' "$(reply '"\(.result) \(.detail)"')" 'failed FAIL timer off'

# shellcheck disable=SC2016
run $'reboot 1\nrefresh\nrefresh $(id)\nrefresh 1 2\ncheck 1; id\n\n{"command":"refresh"}'
expect 'invalid requests get no reply' "$(<"${work}/replies")" ''
expect 'invalid requests run nothing' "$(cat "${work}/systemctl" "${work}/checker")" ''

printf 'infrastructure-command-listener tests passed\n'
