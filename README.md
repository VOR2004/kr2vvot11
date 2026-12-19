# Развёртывание Nextcloud в Yandex Cloud

Terraform создаёт облачную инфраструктуру, Ansible устанавливает **Nextcloud
30.0.17** из официального архива с Apache 2.4, PostgreSQL 16 и PHP 8.3.
Приложение доступно по HTTP на порту 80, по домену и публичному IPv4,
без TLS и перенаправления на HTTPS.

## Инфраструктура

Один root-модуль создаёт сеть, подсеть `10.42.11.0/24`, группу безопасности,
виртуальную машину и A-запись `files.vvot11.itiscl.ru.` с TTL 600.
Всё применяется одной командой `terraform apply` и хранится в одном state.

Параметры ВМ: Ubuntu 24.04 LTS (`ubuntu-2404-lts`), `standard-v3`,
4 vCPU с `core_fraction = 100`, 8 ГБ RAM, SSD `network-ssd` на 20 ГБ,
прерываемая ВМ с публичным IPv4. Зона ВМ и подсети — `ru-central1-d`.
Входящие подключения: TCP 22 и 80 из интернета. Исходящий трафик разрешён.

Все настройки находятся в `locals.tf`.

Существующая публичная DNS-зона имеет домен `vvot11.itiscl.ru.` и имя ресурса
`ru-itiscl-vvot11`.

## Локальная подготовка

Команды выполняются в Ubuntu 24.04. Нужны Terraform, настроенный `yc` и SSH-ключ.
Провайдер Yandex зафиксирован на версии `0.267.0`.

```bash
cd /mnt/c/Users/mrvor/bebroid/kr2vvot11

# Выполнять также в каждом новом терминале перед работой с Terraform.
export TF_DATA_DIR="$HOME/.local/share/kr2-nextcloud/terraform"
mkdir -p "$TF_DATA_DIR" "$HOME/.local/state/kr2-nextcloud"
chmod 700 "$TF_DATA_DIR" "$HOME/.local/state/kr2-nextcloud"

terraform init \
  -backend-config="path=$HOME/.local/state/kr2-nextcloud/terraform.tfstate"
terraform fmt -check
terraform validate
```

Провайдер и служебные файлы скачиваются в `TF_DATA_DIR` вне проекта.
State и его резервная копия хранятся в `~/.local/state/kr2-nextcloud/`.
Не удаляйте эти каталоги до удаления облачных ресурсов. Работайте из одного
root-модуля, без дополнительных workspaces и отдельных state-файлов.
Файл `.terraform.lock.hcl`, создаваемый при `init`, следует добавить в Git.

## Просмотр плана

IAM-токен передаётся через переменную окружения, а не файл проекта.
Команда ниже сохраняет его без вывода значения на экран:

```bash
export YC_TOKEN="$(yc iam create-token)"
terraform plan
```

Токен действует не больше 12 часов. При необходимости повторите его получение.
Не добавляйте в репозиторий секреты, ключи, state и бинарные планы Terraform.

## Создание и проверка

Следующие команды создают платные облачные ресурсы. Запускайте их на этапе
развёртывания, после проверки плана:

```bash
terraform apply
terraform output -raw vm_public_ip
dig +short files.vvot11.itiscl.ru
yc dns zone list-records ru-itiscl-vvot11
```

Повторный `terraform apply` должен завершиться с `No changes`.
До установки приложения через Ansible HTTP-сервис на ВМ ещё не настроен.

## Локальный Ansible

Ansible запускается в локальной Ubuntu, установка приложения выполняется на ВМ.
Окружение Python и коллекции находятся вне репозитория:

```bash
sudo apt update
sudo apt install -y python3-venv openssh-client
mkdir -p "$HOME/.venvs"
python3 -m venv "$HOME/.venvs/kr2-nextcloud"
source "$HOME/.venvs/kr2-nextcloud/bin/activate"
python -m pip install "ansible-core==2.21.7"
ansible-galaxy collection install -r ansible/requirements.yml \
  -p "$HOME/.ansible/collections"
```

В каждом новом терминале активируйте окружение командой `source` выше.
Файл `ansible/requirements.yml` фиксирует используемые версии коллекций:
`community.general` 14.1.0 и `community.postgresql` 5.1.5.

## Инвентарь и подключение

Из корня проекта, с тем же `TF_DATA_DIR`, получите адрес из Terraform output.
Инвентарь — статический INI с одним хостом; он создаётся в домашней папке Ubuntu.
При пересоздании ВМ выполните этот блок снова:

```bash
VM_IP="$(terraform output -raw vm_public_ip)"
export NEXTCLOUD_DOMAIN="$(terraform output -raw nextcloud_domain)"

printf '[nextcloud]\n%s ansible_user=ubuntu ansible_python_interpreter=/usr/bin/python3\n' \
  "$VM_IP" > "$HOME/.local/state/kr2-nextcloud/inventory.ini"
chmod 600 "$HOME/.local/state/kr2-nextcloud/inventory.ini"

ssh -i "$HOME/.ssh/kr2-nextcloud" "ubuntu@$VM_IP"
# После входа на ВМ: exit
```

При первом SSH-подключении подтвердите ключ сервера, проверив, что адрес относится
к созданной ВМ. Если приватный ключ защищён парольной фразой, загрузите его
в локальный SSH-агент перед запуском Ansible:

```bash
eval "$(ssh-agent -s)"
ssh-add "$HOME/.ssh/kr2-nextcloud"
```

Проверка без установки приложения:

```bash
ansible-playbook -i "$HOME/.local/state/kr2-nextcloud/inventory.ini" \
  ansible/nextcloud.yml --syntax-check

ansible -i "$HOME/.local/state/kr2-nextcloud/inventory.ini" nextcloud \
  --private-key "$HOME/.ssh/kr2-nextcloud" -m ansible.builtin.ping
```

## Пароли и установка Nextcloud

Создайте две независимые случайные строки и сохраните их в своём менеджере
паролей. Например, эта локальная команда выведет две строки:

```bash
python3 -c 'import secrets; print(secrets.token_urlsafe(32)); print(secrets.token_urlsafe(32))'
```

Одну используйте для PostgreSQL, другую — для администратора Nextcloud.
Передавайте их через переменные окружения; ввод через `read -s` не отображается
и не записывается как значение в историю команд:

```bash
read -rsp 'Пароль пользователя БД: ' NEXTCLOUD_DB_PASSWORD; echo
export NEXTCLOUD_DB_PASSWORD
read -rsp 'Пароль администратора Nextcloud: ' NEXTCLOUD_ADMIN_PASSWORD; echo
export NEXTCLOUD_ADMIN_PASSWORD

ansible-playbook -i "$HOME/.local/state/kr2-nextcloud/inventory.ini" \
  --private-key "$HOME/.ssh/kr2-nextcloud" ansible/nextcloud.yml
```

Логин администратора — `admin`. Не публикуйте пароли в логах или репозитории.
После открытия нового терминала снова экспортируйте домен из Terraform и введите
те же сохранённые пароли. Повторно генерировать пароли для существующей установки
не нужно: playbook не меняет пароль уже созданного пользователя БД и не запускает
установку заново при наличии `/var/www/nextcloud/config/config.php`.
Задачи, содержащие пароли, используют `no_log: true`.

Playbook устанавливает `acl` до задач с `become_user: postgres`, создаёт роль и
базу через модули `community.postgresql`, скачивает архив на ВМ в
`/var/cache/nextcloud` с проверкой официальной SHA256 и распаковывает его в
`/var/www/nextcloud`. Каталог данных — `/var/www/nextcloud-data`.
Установка производится через `occ maintenance:install` от `www-data`.

Все требуемые PHP-расширения обеспечиваются пакетами `php8.3-common`,
`php8.3-cli`, `php8.3-curl`, `php8.3-gd`, `php8.3-intl`, `php8.3-mbstring`,
`php8.3-xml`, `php8.3-zip`, `php8.3-pgsql`, `php8.3-bcmath` и встроенными
в PHP модулями. Apache использует `libapache2-mod-php8.3`.

Apache получает `/etc/apache2/sites-available/nextcloud.conf` из Jinja2-шаблона
и ссылку в `sites-enabled`; сайт `000-default` отключается. PHP-настройки
размещаются в `99-nextcloud.ini` для Apache и CLI. Изменения конфигурации
вызывают handler с `service: state=reloaded`. `trusted_domains[0]` содержит IP,
`trusted_domains[1]` — домен. Фоновые задания запускаются через cron каждые
пять минут. Вызовы `command` используются только для `occ`.

## Проверка приложения и повторного запуска

В конце playbook проверяются HTTP-коды для обоих имён хоста и `status.php`
на установленную версию и отключённый maintenance mode. После успешной установки
проверьте доступ из локальной Ubuntu:

```bash
curl -sI "http://$NEXTCLOUD_DOMAIN/"
curl -sI "http://$VM_IP/"
```

Ожидается код 200 или 302. Откройте `http://files.vvot11.itiscl.ru/` и
`http://<публичный-IP>/` в браузере, войдите как `admin` с сохранённым паролем.
Затем повторите тот же `ansible-playbook` с теми же паролями: ожидаются
`failed=0`, `unreachable=0` и `changed=0` при неизменной конфигурации и свежем
APT-кеше. Обновление кеша по истечении часа зависит от внешних репозиториев.
База, данные и учётная запись при повторном запуске сохраняются.

## Удаление ресурсов

В том же терминале и с тем же `TF_DATA_DIR` и state:

```bash
terraform destroy
```

Будут удалены созданные модулем ресурсы, включая загрузочный диск и A-запись.
Существующая DNS-зона и её остальные записи останутся.
