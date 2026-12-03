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

variable "image" {
  description = "Cloud Run にデプロイするコンテナイメージ。scripts/deploy.sh がビルドしたタグを渡す"
  type        = string
}

variable "gemini_model" {
  description = "バックエンドが Vertex AI で呼ぶ Gemini のモデル名"
  type        = string
  default     = "gemini-4-neon"
}

variable "vertex_location" {
  description = "Vertex AI のロケーション。現行の Gemini は global でしか提供されない"
  type        = string
  default     = "global"
}
