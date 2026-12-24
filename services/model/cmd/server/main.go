// Package main serves Core ML model metadata and bundles.
package main

import (
	"bytes"
	"encoding/json"
	"io"
	"log"
	"net/http"
	"os"
	"path/filepath"
	"strings"
	"time"

	fsadapter "github.com/EthanShen10086/msgguard/pkg/adapters/filesystem"
	memadapters "github.com/EthanShen10086/msgguard/pkg/adapters/memory"
	"github.com/EthanShen10086/msgguard/pkg/httpauth"
	"github.com/EthanShen10086/msgguard/pkg/httpserver"
	"github.com/EthanShen10086/msgguard/pkg/ports"
)

func main() {
	dir := envOr("MODEL_STORAGE_PATH", "../../deploy/models")
	reg, err := fsadapter.NewModelRegistry(dir)
	if err != nil {
		log.Fatal(err)
	}
	authSecret := envOr("AUTH_SECRET", "")
	allowDev := os.Getenv("MSGGUARD_ENV") != "production" && os.Getenv("MSGGUARD_ENV") != "prod"
	if err := memadapters.ValidateSecret(authSecret, os.Getenv("MSGGUARD_ENV"), allowDev); err != nil && !allowDev {
		log.Fatal(err)
	}
	if authSecret == "" && allowDev {
		authSecret = "msgguard-dev-secret"
	}
	auth := memadapters.NewAuthWithOptions(authSecret, allowDev)
	modelAuth := os.Getenv("MODEL_DOWNLOAD_AUTH_REQUIRED") == "true"
	srv := &server{registry: reg, dir: dir}
	mux := http.NewServeMux()
	httpserver.RegisterHealth(mux)
	mux.HandleFunc("/api/v1/models/latest", srv.latest)
	mux.HandleFunc("/api/v1/models/register", httpauth.RequirePermission(auth, auth, "models", "write", srv.register))
	if modelAuth {
		mux.HandleFunc("/api/v1/models/", httpauth.RequireModelRead(auth, auth, srv.route))
	} else {
		mux.HandleFunc("/api/v1/models/", srv.route)
	}
	port := envOr("PORT", "8083")
	handler := httpserver.LimitBody(1 << 20)(httpserver.Recover(mux))
	if err := httpserver.ListenAndServe(&http.Server{Addr: ":" + port, Handler: handler}); err != nil {
		log.Fatal(err)
	}
}

type server struct {
	registry ports.ModelRegistry
	dir      string
}

func (s *server) route(w http.ResponseWriter, r *http.Request) {
	if strings.HasSuffix(r.URL.Path, "/latest") || r.Method != http.MethodGet {
		http.NotFound(w, r)
		return
	}
	if strings.Contains(r.URL.Path, "/download/") {
		s.download(w, r)
		return
	}
	http.NotFound(w, r)
}

func (s *server) latest(w http.ResponseWriter, r *http.Request) {
	if r.Method != http.MethodGet {
		http.Error(w, "method not allowed", http.StatusMethodNotAllowed)
		return
	}
	locale := r.URL.Query().Get("locale")
	if locale == "" {
		locale = "zh-Hans"
	}
	meta, err := s.registry.GetLatest(r.Context(), locale)
	if err != nil {
		http.Error(w, err.Error(), http.StatusInternalServerError)
		return
	}
	w.Header().Set("Content-Type", "application/json")
	w.Header().Set("ETag", meta.Checksum)
	json.NewEncoder(w).Encode(map[string]any{
		"version": meta.Version, "locale": meta.Locale,
		"checksum":       meta.Checksum,
		"url":            "/api/v1/models/" + meta.Version + "/download/spam_classifier.mlmodel",
		"bayes_url":      "/api/v1/models/" + meta.Version + "/download/bayes_model.json",
		"featurizer_url": "/api/v1/models/" + meta.Version + "/download/coreml_featurizer.json",
		"minIOS":         "17.0",
	})
}

func (s *server) register(w http.ResponseWriter, r *http.Request) {
	if r.Method != http.MethodPost {
		http.Error(w, "method not allowed", http.StatusMethodNotAllowed)
		return
	}
	body, err := io.ReadAll(r.Body)
	if err != nil {
		http.Error(w, "invalid body", http.StatusBadRequest)
		return
	}
	var meta ports.ModelMeta
	if err := json.Unmarshal(body, &meta); err != nil {
		http.Error(w, err.Error(), http.StatusBadRequest)
		return
	}
	if err := s.registry.Register(r.Context(), meta); err != nil {
		http.Error(w, err.Error(), http.StatusInternalServerError)
		return
	}
	w.WriteHeader(http.StatusCreated)
	json.NewEncoder(w).Encode(map[string]string{"status": "registered"})
}

func (s *server) download(w http.ResponseWriter, r *http.Request) {
	if r.Method != http.MethodGet {
		http.Error(w, "method not allowed", http.StatusMethodNotAllowed)
		return
	}
	parts := strings.Split(strings.TrimPrefix(r.URL.Path, "/api/v1/models/"), "/")
	if len(parts) < 3 || parts[1] != "download" {
		http.NotFound(w, r)
		return
	}
	version, name := parts[0], parts[2]
	if !safeSegment(version) || !safeSegment(name) {
		http.NotFound(w, r)
		return
	}
	data, err := s.registry.GetArtifact(r.Context(), version, name)
	if err != nil || data == nil {
		for _, loc := range []string{"zh-Hans", "en-US"} {
			data, err = readUnder(filepath.Join(s.dir, loc), filepath.Join(version, name))
			if err == nil {
				break
			}
		}
	}
	if err != nil || data == nil {
		data, err = readUnder(filepath.Join(s.dir, "..", "..", "ml", "output"), name)
	}
	if err != nil {
		http.NotFound(w, r)
		return
	}
	w.Header().Set("Content-Type", "application/octet-stream")
	w.Header().Set("X-Content-Type-Options", "nosniff")
	http.ServeContent(w, r, name, time.Time{}, bytes.NewReader(data))
}

func envOr(k, d string) string {
	if v := os.Getenv(k); v != "" {
		return v
	}
	return d
}

// safeSegment reports whether s is a single, non-traversing path element.
func safeSegment(s string) bool {
	return s != "" && s != "." && s != ".." && !strings.ContainsAny(s, "/"+string(rune(92))) && filepath.IsLocal(s)
}

// readUnder reads rel confined to dir via os.Root, which rejects traversal.
func readUnder(dir, rel string) ([]byte, error) {
	root, err := os.OpenRoot(dir)
	if err != nil {
		return nil, err
	}
	defer root.Close()
	return root.ReadFile(filepath.ToSlash(rel))
}
