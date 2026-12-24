// Package httpserver provides shared HTTP hardening: panic recovery,
// health probes, body limits, secret redaction, and graceful shutdown.
package httpserver

import (
	"context"
	"crypto/sha256"
	"crypto/subtle"
	"encoding/json"
	"log"
	"net/http"
	"os"
	"os/signal"
	"regexp"
	"runtime/debug"
	"strings"
	"syscall"
	"time"
)

const defaultMaxBody = 1 << 20 // 1 MiB

var secretPattern = regexp.MustCompile(`(?i)(authorization|bearer|token|secret|password|api[_-]?key|private[_-]?key)\s*[:=]\s*\S+`)

// Recover catches panics in HTTP handlers and returns 500.
func Recover(next http.Handler) http.Handler {
	return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		defer func() {
			if rec := recover(); rec != nil {
				log.Printf("panic recovered: %v path=%s stack=%s", rec, r.URL.Path, debug.Stack())
				http.Error(w, http.StatusText(http.StatusInternalServerError), http.StatusInternalServerError)
			}
		}()
		next.ServeHTTP(w, r)
	})
}

// LimitBody caps request bodies to max bytes.
func LimitBody(max int64) func(http.Handler) http.Handler {
	if max <= 0 {
		max = defaultMaxBody
	}
	return func(next http.Handler) http.Handler {
		return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
			if r.Body != nil {
				r.Body = http.MaxBytesReader(w, r.Body, max)
			}
			next.ServeHTTP(w, r)
		})
	}
}

// RegisterHealth mounts /health, /healthz (liveness) and /readyz (readiness).
// /health keeps the historical "ok" payload used by existing probes and docs.
func RegisterHealth(mux *http.ServeMux) {
	live := func(w http.ResponseWriter, _ *http.Request) {
		w.WriteHeader(http.StatusOK)
		_, _ = w.Write([]byte("ok"))
	}
	ready := func(w http.ResponseWriter, _ *http.Request) {
		w.Header().Set("Content-Type", "application/json")
		w.WriteHeader(http.StatusOK)
		_ = json.NewEncoder(w).Encode(map[string]string{"status": "ok"})
	}
	mux.HandleFunc("/health", live)
	mux.HandleFunc("/healthz", live)
	mux.HandleFunc("/readyz", ready)
}

// ListenAndServe starts srv and shuts down on SIGINT/SIGTERM.
func ListenAndServe(srv *http.Server) error {
	if srv.ReadTimeout == 0 {
		srv.ReadTimeout = 15 * time.Second
	}
	if srv.WriteTimeout == 0 {
		srv.WriteTimeout = 30 * time.Second
	}
	if srv.IdleTimeout == 0 {
		srv.IdleTimeout = 60 * time.Second
	}
	if srv.ReadHeaderTimeout == 0 {
		srv.ReadHeaderTimeout = 5 * time.Second
	}

	errCh := make(chan error, 1)
	go func() {
		defer func() {
			if rec := recover(); rec != nil {
				log.Printf("server goroutine panic: %v stack=%s", rec, debug.Stack())
				errCh <- http.ErrServerClosed
			}
		}()
		if err := srv.ListenAndServe(); err != nil && err != http.ErrServerClosed {
			errCh <- err
			return
		}
		errCh <- nil
	}()

	quit := make(chan os.Signal, 1)
	signal.Notify(quit, syscall.SIGINT, syscall.SIGTERM)
	select {
	case err := <-errCh:
		return err
	case <-quit:
		ctx, cancel := context.WithTimeout(context.Background(), 10*time.Second)
		defer cancel()
		return srv.Shutdown(ctx)
	}
}

// Go runs fn in a goroutine with panic recovery.
func Go(fn func()) {
	go func() {
		defer func() {
			if rec := recover(); rec != nil {
				log.Printf("goroutine panic recovered: %v stack=%s", rec, debug.Stack())
			}
		}()
		fn()
	}()
}

// Redact masks tokens, secrets, and common PII-bearing header values in logs.
func Redact(s string) string {
	if s == "" {
		return s
	}
	out := secretPattern.ReplaceAllString(s, "${1}=[REDACTED]")
	if strings.Contains(strings.ToLower(out), "bearer ") {
		return "[REDACTED]"
	}
	return out
}

// ConstantTimeEqual compares secrets without leaking length via early return
// on the raw strings (hashes first, then subtle.ConstantTimeCompare).
func ConstantTimeEqual(a, b string) bool {
	ah := sha256.Sum256([]byte(a))
	bh := sha256.Sum256([]byte(b))
	return subtle.ConstantTimeCompare(ah[:], bh[:]) == 1
}
