package proxy

import (
	"bytes"
	"context"
	"fmt"
	"net/http"
	"path/filepath"
	"testing"
	"time"
)

func newTestCache(t *testing.T) *Cache {
	t.Helper()
	cache, err := OpenCache(filepath.Join(t.TempDir(), "cache.sqlite"))
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { cache.Close() })
	return cache
}

func putEntry(t *testing.T, cache *Cache, key string, storedAt time.Time, size int) {
	t.Helper()
	err := cache.put(context.Background(), key, &cachedResponse{
		status: 200, header: http.Header{}, body: bytes.Repeat([]byte("x"), size), storedAt: storedAt,
	})
	if err != nil {
		t.Fatal(err)
	}
}

func cachedKeys(t *testing.T, cache *Cache, keys ...string) map[string]bool {
	t.Helper()
	present := make(map[string]bool)
	for _, key := range keys {
		response, err := cache.get(context.Background(), key)
		if err != nil {
			t.Fatal(err)
		}
		present[key] = response != nil
	}
	return present
}

func TestPurgeDeletesEntriesOlderThanMaxAge(t *testing.T) {
	cache := newTestCache(t)
	now := time.Date(2026, 1, 2, 3, 4, 5, 0, time.UTC)
	// More old entries than one batch, to cover the loop.
	for i := range purgeBatch + 50 {
		putEntry(t, cache, fmt.Sprintf("old-%d", i), now.Add(-8*24*time.Hour), 10)
	}
	putEntry(t, cache, "expired-but-kept", now.Add(-6*24*time.Hour), 10)
	putEntry(t, cache, "fresh", now, 10)
	deleted, err := cache.Purge(context.Background(), now, 7*24*time.Hour, 1<<30)
	if err != nil || deleted != purgeBatch+50 {
		t.Fatalf("deleted %d, error %v", deleted, err)
	}
	got := cachedKeys(t, cache, "old-0", fmt.Sprintf("old-%d", purgeBatch+49), "expired-but-kept", "fresh")
	if got["old-0"] || got[fmt.Sprintf("old-%d", purgeBatch+49)] || !got["expired-but-kept"] || !got["fresh"] {
		t.Fatalf("entries after purge: %v", got)
	}
	// A second run finds nothing left to delete.
	if deleted, err := cache.Purge(context.Background(), now, 7*24*time.Hour, 1<<30); err != nil || deleted != 0 {
		t.Fatalf("second purge deleted %d, error %v", deleted, err)
	}
}

func TestPurgeEvictsOldestEntriesUntilWithinMaxBytes(t *testing.T) {
	cache := newTestCache(t)
	ctx := context.Background()
	now := time.Date(2026, 1, 2, 3, 4, 5, 0, time.UTC)
	const entries, entrySize, maxBytes = 40, 100 << 10, 1 << 20
	keys := make([]string, entries)
	for i := range entries {
		keys[i] = fmt.Sprintf("entry-%02d", i)
		// Higher indexes are newer; the newest is stored at now itself.
		putEntry(t, cache, keys[i], now.Add(time.Duration(i-entries+1)*time.Minute), entrySize)
	}
	if used, err := cache.usedBytes(ctx); err != nil || used <= maxBytes {
		t.Fatalf("setup used %d bytes, error %v", used, err)
	}
	deleted, err := cache.Purge(ctx, now, 7*24*time.Hour, maxBytes)
	if err != nil {
		t.Fatal(err)
	}
	used, err := cache.usedBytes(ctx)
	if err != nil || used > maxBytes {
		t.Fatalf("used %d bytes after purge, error %v", used, err)
	}
	// Roughly ten 100 KiB entries fit in 1 MiB; evicting far more would mean
	// the estimate overshoots.
	if deleted < entries-10 || deleted > entries-7 {
		t.Fatalf("deleted %d of %d entries", deleted, entries)
	}
	got := cachedKeys(t, cache, keys...)
	for i, key := range keys {
		if want := i >= int(deleted); got[key] != want {
			t.Fatalf("%s present = %t, want %t (deleted %d)", key, got[key], want, deleted)
		}
	}
	// Freed pages are reused, so refilling does not grow the file.
	var pagesBefore, pagesAfter int64
	if err := cache.db.QueryRowContext(ctx, "PRAGMA page_count").Scan(&pagesBefore); err != nil {
		t.Fatal(err)
	}
	for i := range int(deleted) {
		putEntry(t, cache, fmt.Sprintf("refill-%02d", i), now, entrySize)
	}
	if err := cache.db.QueryRowContext(ctx, "PRAGMA page_count").Scan(&pagesAfter); err != nil {
		t.Fatal(err)
	}
	// Allow a few pages of index growth: without reuse the refill alone would
	// add about 25 pages per entry.
	if pagesAfter > pagesBefore+8 {
		t.Fatalf("file grew from %d to %d pages despite free pages", pagesBefore, pagesAfter)
	}
}

func TestPurgeStopsWhenLimitIsBelowEmptyDatabaseSize(t *testing.T) {
	cache := newTestCache(t)
	now := time.Date(2026, 1, 2, 3, 4, 5, 0, time.UTC)
	putEntry(t, cache, "only", now, 10)
	deleted, err := cache.Purge(context.Background(), now, time.Hour, 1)
	if err != nil || deleted != 1 {
		t.Fatalf("deleted %d, error %v", deleted, err)
	}
}
