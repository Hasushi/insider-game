# Cloud Run は URL を 2 つ持つ。uri は <name>-<ランダム>-an.a.run.app を返すが、
# アプリが埋め込むのはプロジェクト番号で決まる <name>-<番号>.<region>.run.app の方。
output "service_url" {
  description = "アプリが埋め込む Cloud Run サービスの URL（プロジェクト番号入り）"
  value       = one([for u in google_cloud_run_v2_service.backend.urls : u if strcontains(u, "-${data.google_project.this.number}.")])
}

output "image_repository" {
  description = "イメージを push する Artifact Registry のパス"
  value       = "${google_artifact_registry_repository.insider_game.location}-docker.pkg.dev/${var.project_id}/${google_artifact_registry_repository.insider_game.repository_id}"
}

output "builder_service_account" {
  description = "Cloud Build が使うサービスアカウントのメールアドレス"
  value       = google_service_account.builder.email
}
