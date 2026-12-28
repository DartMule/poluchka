# Запуск на VPS

## Целевая среда

Для запуска нужны Linux, Docker Compose, nginx и домен с HTTPS.
В примерах используется каталог `/srv/poluchka`. `compose.vps.yaml` использует
host network Linux: API слушает **только `127.0.0.1:8080`**. Порт не публикуется
наружу. nginx на хосте проксирует отдельный домен к API. `TRUSTED_PROXY_IP`
равен `127.0.0.1`; входной X-Forwarded-For перезаписывается адресом клиента.
Заголовки от других адресов не используются для лимита запросов.

Схема рассчитана на прямую DNS-запись без внешнего CDN/proxy.
Используется один экземпляр API; несколько процессов с одним JSON-файлом
не поддерживаются. Формат финансового журнала этим изменением не меняется.
`server-data` и `server-backups` — постоянные тома. Healthcheck `/healthz`
проверяет HTTP-процесс, а не Telegram, запись на диск или пригодность копии.
Размер контейнерных логов ограничен.

## Вход и конфигурация

Доступ выдаётся через [Telegram-бота](telegram-access.md): отдельное одобрение
владельцем и одноразовый код для приложения. Наличие VPN-подписки не даёт
доступ к бюджету автоматически.

Секрет моста сгенерирован на VPS и хранится в `.env` двух проектов:
`TELEGRAM_BRIDGE_KEY` у API и `POLUCHKA_BRIDGE_KEY` у VPN-бота.
Права файлов — 0600. Токен Telegram остаётся только у бота.
В Compose бота добавлен `poluchka.soyjanks.online:host-gateway`: запросы
к API проходят через nginx на том же VPS с обычной проверкой сертификата.
Это устраняет зависимость внутренней связи от отрицательного DNS-кеша
резолвера VPS, который после появления A-записи продолжал отдавать NXDOMAIN.
На других компьютерах DNS проверяйте отдельно; для локальной проверки на VPS
можно использовать `curl --resolve poluchka.soyjanks.online:443:127.0.0.1 ...`.

ID владельцев у обоих сервисов должны совпадать. Не выводите `.env`
или полный результат `docker inspect`/`compose config` в общедоступный журнал.

Новый production-том создаёт пустые бюджеты. `API_DOMAIN` в примере — памятка:
nginx использует конкретное имя, клиент получает адрес через `API_URL`.
`SERVER_PORT` меняет порт базового Compose; вариант VPS закреплён на 8080.
При смене порта согласованно измените VPS Compose, healthcheck и nginx.

## Настройка и запуск API

Только для новой установки, из `/srv/poluchka`:

```sh
umask 077
cp .env.example .env
chmod 600 .env
```

При новой установке задайте случайный `TELEGRAM_BRIDGE_KEY` и список
`TELEGRAM_ADMIN_IDS`. Согласованно настройте ключ и адрес API у существующего
бота. На действующем VPS `.env` уже настроен: не перезаписывайте его примером.
`BACKUP_INTERVAL` по умолчанию равен 24h.

```sh
docker compose -f compose.vps.yaml config --quiet
docker compose -f compose.vps.yaml build --pull
docker compose -f compose.vps.yaml up -d
docker compose -f compose.vps.yaml ps
docker compose -f compose.vps.yaml logs --tail=100 server
curl --fail http://127.0.0.1:8080/healthz
```

Во всех командах используйте один каталог и файл Compose, чтобы сохранить
имена томов. `docker compose down -v` удаляет данные и копии.

## nginx и HTTPS

Действующий сайт: `/etc/nginx/sites-available/poluchka.soyjanks.online`.
HTTPS и перенаправление с HTTP уже настроены, API проксируется на loopback.
`deploy/nginx.conf` — исходный HTTP-шаблон для первичной установки.
Следующие команды нужны только на новом сервере после настройки DNS;
перед ними сохраните `/etc/nginx` с ограниченными правами:

```sh
sudo install -m 644 deploy/nginx.conf /etc/nginx/sites-available/poluchka.soyjanks.online
sudo ln -s /etc/nginx/sites-available/poluchka.soyjanks.online /etc/nginx/sites-enabled/poluchka.soyjanks.online
sudo nginx -t
sudo certbot --nginx -d poluchka.soyjanks.online --redirect
sudo nginx -t
sudo systemctl reload nginx
```

Certbot получает сертификат и добавляет HTTPS. Не подключайте реальные
клиенты до успешного TLS. Параллельно проверьте, что прежний
`https://sub.soyjanks.online/` работает и `certbot.timer` активен.
Правила proxy: [nginx](https://nginx.org/en/docs/http/ngx_http_proxy_module.html).
Получение сертификата: [Certbot](https://eff-certbot.readthedocs.io/en/stable/using.html#nginx).
`deploy/Caddyfile` оставлен как справочный вариант для отдельного чистого
сервера; на этом VPS он не используется.

## Приёмка выпуска

1. `curl --fail https://poluchka.soyjanks.online/healthz` → `{"status":"ok"}`.
   HTTP перенаправляет на HTTPS, сертификат доверенный.
2. POST `/auth/debug`, `/test-mail`, `/test-network` возвращает 404.
3. Соберите клиент с `--dart-define=API_URL=https://poluchka.soyjanks.online`.
   Для macOS: `fvm flutter build macos --release --dart-define=API_URL=https://poluchka.soyjanks.online`.
   На этом Mac используйте общую очередь из [инструкции](new-app.md#клиент).
4. Пройдите SC-01–SC-05 из [реестра](user-scenarios.md) с настоящим ботом.
   Два Telegram ID видят разные бюджеты. Данные приёмки вводите в отдельные профили.
5. Перезапустите API: повторный вход и синхронизация сохраняют записи.
6. Проверьте автономный ввод и второй клиент (SC-09), затем восстановление
   копии в изолированный том (SC-18). Не восстанавливайте поверх рабочего файла.
7. Проверьте права данных, свободное место и внешнюю копию. Только после этого
   фиксируйте готовность к использованию. Автотесты не подтверждают доставку
   реального Telegram, уведомлений и работу на физических устройствах.

## Резервные копии и обновление

API сохраняет снимки в `/data/backups` раз в `BACKUP_INTERVAL`;
первая копия появится после полного интервала. Локальный том не защищает
от потери VPS. Нужна внешняя копия с ограниченным доступом: она содержит
финансовый журнал, Telegram ID, разрешения, хеши временных кодов и сеансы.

Перед обновлением сохраните согласованное состояние при остановленном API.
Имя каталога копии должно быть новым:

```sh
umask 077
mkdir -m 700 ~/poluchka-before-update-YYYYMMDD-HHMMSS
docker compose -f compose.vps.yaml stop server
docker compose -f compose.vps.yaml cp server:/data/state/state.json ~/poluchka-before-update-YYYYMMDD-HHMMSS/state.json
docker compose -f compose.vps.yaml cp server:/data/backups ~/poluchka-before-update-YYYYMMDD-HHMMSS/backups
```

Сохраните копию вне VPS и запишите ревизию исходников/образа. При ошибке
копирования запустите прежний API и устраните ошибку до обновления.
После успешного копирования установите подготовленные исходники,
выполните `build`, `up -d` и приёмку. Для отката нужны предыдущие
исходники/образ. Не подменяйте состояние старой копией без оценки новых записей.

Учебное восстановление выполняется с отдельным именем проекта и базовым
Compose без host network. Сначала создайте контейнер и скопируйте копию:

```sh
docker compose -p poluchka-restore-check -f compose.yaml create server
docker compose -p poluchka-restore-check -f compose.yaml cp /путь/копия.json server:/data/backups/restore.json
docker compose -p poluchka-restore-check -f compose.yaml run --rm --no-deps server --restore /data/backups/restore.json
```

Результат — в отдельном томе `poluchka-restore-check_server-data`.
Команда откажется перезаписывать существующий state.json. Для проверки
работающего восстановленного API задайте свободный `SERVER_PORT`, например
18081, при последующем `up`. Не подключайте к нему реальные клиенты.
Сравните бюджеты и версии, проверьте повторную доставку операций:
[процедура восстановления](new-app.md#резервные-копии-и-восстановление).

## Осталось перед реальной работой

- Ручная проверка настоящего Telegram-кода и release-клиента владельцем.
  Автотесты используют изолированные обновления и тестовый мост.
- Внешние копии, контроль диска, уведомления об ошибках резервирования
  и учебное восстановление тома.
- Ручные проверки целевых платформ и разрешений из реестра сценариев.

Свежие результаты проверок: [протокол](launch-verification.md).

## Обновление VPN-бота

Интеграция описана в [Telegram-доступе](telegram-access.md).
Перед обновлением сохраните резервную копию образа и конфигурации бота.
Ключ моста не включён в репозиторий. Не заменяйте весь production checkout
локальной рабочей копией: в ней могут отсутствовать актуальные правила VPN.
После пересоздания `web` пересоздайте `telegram-relay` и проверьте `getMe`,
работу gateway, `/healthz`, а затем ручной путь входа.

## Ежедневная внешняя копия и проверка восстановления

Для установки в /opt/poluchka предусмотрены служба и таймер systemd в deploy.
На хосте нужен restic и отдельный инициализированный репозиторий за пределами
VPS. В /etc/poluchka-backup.env с правами 0600 задайте RESTIC_REPOSITORY,
RESTIC_PASSWORD_FILE, настройки доступа к хранилищу и BACKUP_ALERT — абсолютный
путь к исполняемому обработчику уведомлений владельца. Он получает один
аргумент с сообщением без данных бюджета. Сохраните пароль отдельно от VPS.

Скопируйте оба файла poluchka-backup.* в /etc/systemd/system, выполните
`systemctl daemon-reload` и `systemctl start poluchka-backup.service`.
Проверьте журнал службы и доставку тестового оповещения. Затем включите
`systemctl enable --now poluchka-backup.timer`. При другом пути установки
скорректируйте WorkingDirectory и ExecStart.

Служба передаёт атомарный снимок состояния в restic, читает его обратно и
запускает --restore в изолированном контейнере с временной памятью без сети.
После успешной проверки сохраняет 14 дневных, 8 недельных и 6 месячных
снимков. Очистку неиспользуемых блоков restic prune планируйте отдельно.
Контролируйте дату последнего снимка вне VPS на случай остановки самого хоста.
