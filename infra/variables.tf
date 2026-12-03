variable "project_id" {
  description = "GCP プロジェクト ID"
  type        = string
  default     = "hasu-play-ground"
}

variable "region" {
  description = "Cloud Run と Artifact Registry を置くリージョン"
  type        = string
  default     = "asia-northeast1"
}
