locals {
  folder_id = "b1gvbnk89rh9hl50m42r"
  zone      = "ru-central1-d"
  prefix    = "kr2-vvot11"
  domain    = "files.vvot11.itiscl.ru"
  pub-key   = "~/.ssh/kr2-nextcloud.pub"

  # Actual name of the existing public zone, not its DNS domain or ID.
  dns_zone_name = "ru-itiscl-vvot11"
  subnet_cidr   = "10.42.11.0/24"
}
