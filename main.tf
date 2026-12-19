data "yandex_compute_image" "ubuntu" {
  family = "ubuntu-2404-lts"
}

data "yandex_dns_zone" "student" {
  name      = local.dns_zone_name
  folder_id = local.folder_id
}

resource "yandex_vpc_network" "nextcloud" {
  name = "${local.prefix}-network"
}

resource "yandex_vpc_subnet" "nextcloud" {
  name           = "${local.prefix}-subnet"
  zone           = local.zone
  network_id     = yandex_vpc_network.nextcloud.id
  v4_cidr_blocks = [local.subnet_cidr]
}

resource "yandex_vpc_security_group" "nextcloud" {
  name       = "${local.prefix}-security-group"
  network_id = yandex_vpc_network.nextcloud.id

  ingress {
    description    = "SSH"
    protocol       = "TCP"
    port           = 22
    v4_cidr_blocks = ["0.0.0.0/0"]
  }

  ingress {
    description    = "HTTP"
    protocol       = "TCP"
    port           = 80
    v4_cidr_blocks = ["0.0.0.0/0"]
  }

  egress {
    description    = "All outbound traffic"
    protocol       = "ANY"
    v4_cidr_blocks = ["0.0.0.0/0"]
  }
}

resource "yandex_compute_instance" "nextcloud" {
  name        = "${local.prefix}-vm"
  zone        = local.zone
  platform_id = "standard-v3"

  resources {
    cores         = 4
    memory        = 8
    core_fraction = 100
  }

  scheduling_policy {
    preemptible = true
  }

  boot_disk {
    auto_delete = true

    initialize_params {
      name     = "${local.prefix}-boot-disk"
      image_id = data.yandex_compute_image.ubuntu.id
      type     = "network-ssd"
      size     = 20
    }
  }

  network_interface {
    subnet_id          = yandex_vpc_subnet.nextcloud.id
    nat                = true
    security_group_ids = [yandex_vpc_security_group.nextcloud.id]
  }

  metadata = {
    ssh-keys = "ubuntu:${trimspace(file(pathexpand(local.pub-key)))}"
  }
}

resource "yandex_dns_recordset" "nextcloud" {
  zone_id = data.yandex_dns_zone.student.id
  name    = "${local.domain}."
  type    = "A"
  ttl     = 600
  data    = [yandex_compute_instance.nextcloud.network_interface[0].nat_ip_address]
}
