# Cloud Build（gcloud builds submit）が使うサービスアカウントと、その権限。
resource "google_service_account" "builder" {
  account_id   = "insider-builder"
  display_name = "insider-builder (Cloud Build 用)"

  depends_on = [google_project_service.apis]
}

resource "google_artifact_registry_repository_iam_member" "builder_push" {
  project    = var.project_id
  location   = google_artifact_registry_repository.insider_game.location
  repository = google_artifact_registry_repository.insider_game.name
  role       = "roles/artifactregistry.writer"
  member     = "serviceAccount:${google_service_account.builder.email}"
}

# gcloud builds submit がソースの tarball とビルドログを置くバケット。
# 既定の <project>_cloudbuild と *.cloudbuild-logs.googleusercontent.com は gcloud が作るので、
# ビルド用サービスアカウントの権限を絞れない。専用のバケットを作り、その中だけを渡す。
resource "google_storage_bucket" "build_source" {
  name                        = "${var.project_id}-build-source"
  location                    = var.region
  uniform_bucket_level_access = true
  force_destroy               = true

  lifecycle_rule {
    condition {
      age = 3
    }
    action {
      type = "Delete"
    }
  }

  depends_on = [google_project_service.apis]
}

resource "google_storage_bucket_iam_member" "builder_source" {
  bucket = google_storage_bucket.build_source.name
  role   = "roles/storage.objectViewer"
  member = "serviceAccount:${google_service_account.builder.email}"
}

# ログの書き込みに storage.buckets.get が要る。objectCreator だけでは
# "service account does not have access to the bucket" で失敗する。
resource "google_storage_bucket_iam_member" "builder_logs" {
  bucket = google_storage_bucket.build_source.name
  role   = "roles/storage.legacyBucketWriter"
  member = "serviceAccount:${google_service_account.builder.email}"
}
