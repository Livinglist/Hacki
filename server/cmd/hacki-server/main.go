package main

import (
	"context"
	"errors"
	"fmt"
	"log/slog"
	"net/http"
	"os"
	"os/signal"
	"strconv"
	"syscall"
	"time"

	"github.com/Livinglist/Hacki/server/internal/proxy"
)

// purgeInterval is short because the size limit is only enforced when a purge
// runs; the database can exceed it by whatever is stored in between.
const purgeInterval = 5 * time.Minute

func main() {
	if err := run(); err != nil {
		slog.Error("server stopped", "error", err)
		os.Exit(1)
	}
}

func run() error {
	ttl, err := time.ParseDuration(env("HACKI_CACHE_TTL", "30m"))
	if err != nil || ttl <= 0 {
		return errors.New("HACKI_CACHE_TTL must be a positive Go duration (for example 30m)")
	}
	maxAge, err := time.ParseDuration(env("HACKI_CACHE_MAX_AGE", "168h"))
	if err != nil || maxAge < ttl {
		return errors.New("HACKI_CACHE_MAX_AGE must be a Go duration of at least HACKI_CACHE_TTL (for example 168h)")
	}
	maxBytes, err := strconv.ParseInt(env("HACKI_CACHE_MAX_BYTES", "1073741824"), 10, 64)
	if err != nil || maxBytes <= 0 {
		return errors.New("HACKI_CACHE_MAX_BYTES must be a positive number of bytes (for example 1073741824)")
	}
	if os.Getenv("HACKI_API_KEY") == "" {
		return errors.New("HACKI_API_KEY is required")
	}
	cache, err := proxy.OpenCache(env("HACKI_CACHE_PATH", "data/cache.sqlite"))
	if err != nil {
		return fmt.Errorf("open cache: %w", err)
	}
	defer cache.Close()
	handler, err := proxy.NewHandler(proxy.Config{APIKey: os.Getenv("HACKI_API_KEY"), TTL: ttl}, cache)
	if err != nil {
		return err
	}
	server := &http.Server{
		Addr: env("HACKI_LISTEN_ADDR", "127.0.0.1:8080"), Handler: handler,
		ReadHeaderTimeout: 5 * time.Second, ReadTimeout: 15 * time.Second,
		WriteTimeout: 40 * time.Second, IdleTimeout: 60 * time.Second,
		MaxHeaderBytes: 32 << 10,
	}
	ctx, stop := signal.NotifyContext(context.Background(), syscall.SIGINT, syscall.SIGTERM)
	defer stop()
	purged := make(chan struct{})
	go func() {
		defer close(purged)
		purgeCache(ctx, cache, maxAge, maxBytes)
	}()
	stopped := make(chan struct{})
	go func() {
		defer close(stopped)
		<-ctx.Done()
		shutdownCtx, cancel := context.WithTimeout(context.Background(), 10*time.Second)
		defer cancel()
		if err := server.Shutdown(shutdownCtx); err != nil {
			slog.Warn("graceful shutdown timed out")
			server.Close()
		}
	}()
	slog.Info("Hacki proxy listening", "address", server.Addr)
	err = server.ListenAndServe()
	stop()
	<-stopped
	// The deferred cache.Close must not run underneath a purge.
	<-purged
	if errors.Is(err, http.ErrServerClosed) {
		return nil
	}
	return err
}

// purgeCache trims the cache at startup and then every purgeInterval until ctx
// is done. Without it, a caller could fill the disk with distinct pages.
func purgeCache(ctx context.Context, cache *proxy.Cache, maxAge time.Duration, maxBytes int64) {
	ticker := time.NewTicker(purgeInterval)
	defer ticker.Stop()
	for {
		deleted, err := cache.Purge(ctx, time.Now(), maxAge, maxBytes)
		if err != nil && ctx.Err() == nil {
			slog.Warn("cache purge failed", "error", err)
		} else if deleted > 0 {
			slog.Info("cache purged", "entries", deleted)
		}
		select {
		case <-ticker.C:
		case <-ctx.Done():
			return
		}
	}
}

func env(name, fallback string) string {
	if value := os.Getenv(name); value != "" {
		return value
	}
	return fallback
}
