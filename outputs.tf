output "vm_public_ip" {
  description = "Public IPv4 address for SSH and the Ansible inventory."
  value       = yandex_compute_instance.nextcloud.network_interface[0].nat_ip_address
}

output "nextcloud_domain" {
  description = "Nextcloud domain name."
  value       = local.domain
}
