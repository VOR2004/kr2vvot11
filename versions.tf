terraform {
  required_version = ">= 1.6.0, < 2.0.0"

  required_providers {
    yandex = {
      source  = "yandex-cloud/yandex"
      version = "0.267.0"
    }
  }

  # The state path is supplied by terraform init, outside the repository.
  backend "local" {}
}

# Authentication is provided only through the YC_TOKEN environment variable.
provider "yandex" {
  folder_id = local.folder_id
  zone      = local.zone
}
