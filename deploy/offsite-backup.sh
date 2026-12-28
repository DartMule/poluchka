#!/usr/bin/env bash
# Запуск из корня проекта через системный таймер. Секреты остаются на хосте.
set -euo pipefail
umask 077
: "${BACKUP_ALERT:?Нужен исполняемый обработчик уведомлений}"
notify() {
  local result=$?
  if ((result != 0)); then
    "$BACKUP_ALERT" 'Получка: ошибка копирования или учебного восстановления. Проверьте журнал службы.' || true
  fi
  exit "$result"
}
trap notify EXIT
test -x "$BACKUP_ALERT"
test -n "${RESTIC_PASSWORD_FILE:-}" && test -s "$RESTIC_PASSWORD_FILE" || exit 1
case "${RESTIC_REPOSITORY:-}" in
  sftp:*|s3:*|rest:https:*|b2:*|azure:*|gs:*) ;;
  *) echo 'Укажите отдельное внешнее хранилище restic' >&2; exit 1 ;;
esac
compose=(docker compose -f compose.vps.yaml)
image=$("${compose[@]}" images -q server)
test -n "$image"
host=$(hostname)
# Сервер меняет файл атомарным переименованием. Проверяем именно загруженную копию.
"${compose[@]}" exec -T server cat /data/state/state.json |
  restic backup --stdin --stdin-filename state.json --tag poluchka --host "$host"
restic dump --host "$host" --tag poluchka latest /state.json |
  docker run --rm -i --network none --read-only --tmpfs /tmp:rw,noexec,nosuid,nodev,mode=1777 \
    --entrypoint /bin/sh "$image" -ec \
    'umask 077; cat >/tmp/copy.json; STATE_FILE=/tmp/verified.json poluchka-server --restore /tmp/copy.json'
restic forget --host "$host" --tag poluchka --keep-daily 14 --keep-weekly 8 --keep-monthly 6
