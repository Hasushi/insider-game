output "image_repository" {
  description = "イメージを push する Artifact Registry のパス"
  value       = "${google_artifact_registry_repository.insider_game.location}-docker.pkg.dev/${var.project_id}/${google_artifact_registry_repository.insider_game.repository_id}"
}
