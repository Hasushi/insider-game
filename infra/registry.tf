resource "google_artifact_registry_repository" "insider_game" {
  repository_id = "insider-game"
  location      = var.region
  format        = "DOCKER"
  description   = "インサイダーゲームのバックエンドイメージ"

  depends_on = [google_project_service.apis]
}
