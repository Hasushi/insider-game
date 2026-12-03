package main

import "errors"

type Config struct {
	Port     string
	Project  string
	Location string
	Model    string
}

func loadConfig(getenv func(string) string) (Config, error) {
	cfg := Config{
		Port:     withDefault(getenv("PORT"), "8080"),
		Project:  getenv("GOOGLE_CLOUD_PROJECT"),
		Location: withDefault(getenv("GOOGLE_CLOUD_LOCATION"), "global"),
		Model:    withDefault(getenv("GEMINI_MODEL"), "gemini-4-neon"),
	}
	if cfg.Project == "" {
		return Config{}, errors.New("GOOGLE_CLOUD_PROJECT is required")
	}
	return cfg, nil
}

func withDefault(v, def string) string {
	if v == "" {
		return def
	}
	return v
}
