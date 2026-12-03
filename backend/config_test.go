package main

import "testing"

func envFrom(m map[string]string) func(string) string {
	return func(k string) string { return m[k] }
}

func TestLoadConfigDefaults(t *testing.T) {
	cfg, err := loadConfig(envFrom(map[string]string{"GOOGLE_CLOUD_PROJECT": "p"}))
	if err != nil {
		t.Fatal(err)
	}
	want := Config{Port: "8080", Project: "p", Location: "global", Model: "gemini-4-neon"}
	if cfg != want {
		t.Errorf("got %+v, want %+v", cfg, want)
	}
}

func TestLoadConfigOverrides(t *testing.T) {
	cfg, err := loadConfig(envFrom(map[string]string{
		"PORT":                  "9000",
		"GOOGLE_CLOUD_PROJECT":  "p",
		"GOOGLE_CLOUD_LOCATION": "us-central1",
		"GEMINI_MODEL":          "m",
	}))
	if err != nil {
		t.Fatal(err)
	}
	want := Config{Port: "9000", Project: "p", Location: "us-central1", Model: "m"}
	if cfg != want {
		t.Errorf("got %+v, want %+v", cfg, want)
	}
}

func TestLoadConfigRequiresProject(t *testing.T) {
	if _, err := loadConfig(envFrom(nil)); err == nil {
		t.Error("expected an error when GOOGLE_CLOUD_PROJECT is unset")
	}
}
