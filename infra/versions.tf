terraform {
  required_version = ">= 1.9"

  required_providers {
    google = {
      source  = "hashicorp/google"
      version = "~> 8.0"
    }
  }

  backend "gcs" {
    bucket = "hasu-play-ground-tfstate"
    prefix = "insider-game"
  }
}

provider "google" {
  project = var.project_id
  region  = var.region
}
