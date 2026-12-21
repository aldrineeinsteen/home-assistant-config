#!/usr/bin/env bash
# Runs a fixed set of maintenance commands when Home Assistant asks for them over
# MQTT, so Home Assistant needs no login on this host.
#
# Request (not retained):  "<refresh|check> <numeric request id>"
# Reply (retained JSON):   home/infrastructure/hosts/<NODE_NAME>/result
#
# Nothing in a request is ever executed: unknown commands are ignored.

set -euo pipefail

: "${NODE_NAME:?Set NODE_NAME in the environment file}"
: "${REFRESH_UNITS:?Set REFRESH_UNITS in the environment file}"
: "${CHECK_ARGS:?Set CHECK_ARGS in the environment file}"
: "${MQTT_HOST:?Set MQTT_HOST in the environment file}"
: "${MQTT_USERNAME:?Set MQTT_USERNAME in the environment file}"
: "${MQTT_PASSWORD_FILE:?Set MQTT_PASSWORD_FILE in the environment file}"
: "${RUNTIME_DIRECTORY:?Run this from its systemd unit}"

MQTT_PORT="${MQTT_PORT:-1883}"
COMMAND_TOPIC="${COMMAND_TOPIC:-home/infrastructure/command}"
RESULT_TOPIC="${RESULT_TOPIC:-home/infrastructure/hosts/${NODE_NAME}/result}"
CHECK_SCRIPT="${CHECK_SCRIPT:-/usr/local/sbin/check-publisher-deployment-status}"

read -r -a refresh_units <<<"${REFRESH_UNITS}"
read -r -a check_args <<<"${CHECK_ARGS}"

# The clients read these files, which keeps the password out of the process list.
umask 077
export XDG_CONFIG_HOME="${RUNTIME_DIRECTORY}"
for client in mosquitto_sub mosquitto_pub; do
  printf -- '-h %s\n-p %s\n-u %s\n-P %s\n' \
    "${MQTT_HOST}" "${MQTT_PORT}" "${MQTT_USERNAME}" "$(<"${MQTT_PASSWORD_FILE}")" \
    >"${XDG_CONFIG_HOME}/${client}"
done

publish_result() {
  local payload
  payload="$(
    jq -nc \
      --arg node "${NODE_NAME}" \
      --arg command "$1" \
      --arg id "$2" \
      --arg result "$3" \
      --arg detail "${4:0:500}" \
      --arg updated_at "$(date --iso-8601=seconds)" \
      '{node: $node, command: $command, id: $id, result: $result,
        detail: $detail, updated_at: $updated_at}'
  )"
  mosquitto_pub -t "${RESULT_TOPIC}" -m "${payload}" -r
}

handle_message() {
  local command id extra output result=ok detail
  read -r command id extra <<<"$1" || true
  [[ -z "${extra}" && "${id}" =~ ^[0-9]{1,20}$ ]] || return 0

  case "${command}" in
    refresh)
      if output="$(systemctl start "${refresh_units[@]}" 2>&1)"; then
        detail="Refreshed ${#refresh_units[@]} publisher(s)"
      else
        result=failed
        detail="${output//$'\n'/; }"
      fi
      ;;
    check)
      if output="$("${CHECK_SCRIPT}" "${check_args[@]}" 2>&1)"; then
        detail="$(grep -c '^OK ' <<<"${output}" || true) checks passed"
      else
        result=failed
        detail="$(grep '^FAIL ' <<<"${output}" || printf '%s' "${output}")"
        detail="${detail//$'\n'/; }"
      fi
      ;;
    *)
      return 0
      ;;
  esac

  echo "${command} ${id}: ${result}: ${detail}"
  publish_result "${command}" "${id}" "${result}" "${detail}" ||
    echo "Could not publish the result of ${command} ${id}" >&2
}

# -R skips retained messages, so an old request can never replay after a restart.
mosquitto_sub -R -t "${COMMAND_TOPIC}" | while IFS= read -r message; do
  handle_message "${message}"
done
