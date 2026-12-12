package proxy

import (
	"context"
	"database/sql"
	"encoding/json"
	"errors"
	"fmt"
	"net/http"
	"os"
	"path/filepath"
	"time"

	_ "modernc.org/sqlite"
)

type cachedResponse struct {
	status   int
	header   http.Header
	body     []byte
	storedAt time.Time
}

// Cache persists successful public responses, including expired entries so they
// remain available when Hacker News itself is rate limited. Nothing is removed
// until Purge is called.
type Cache struct {
	db *sql.DB
}

func OpenCache(path string) (*Cache, error) {
	if path == "" {
		return nil, errors.New("cache path must not be empty")
	}
	if err := os.MkdirAll(filepath.Dir(path), 0o700); err != nil {
		return nil, fmt.Errorf("create cache directory: %w", err)
	}
	file, err := os.OpenFile(path, os.O_CREATE|os.O_RDWR, 0o600)
	if err != nil {
		return nil, fmt.Errorf("create cache file: %w", err)
	}
	if err := file.Close(); err != nil {
		return nil, err
	}
	db, err := sql.Open("sqlite", path)
	if err != nil {
		return nil, err
	}
	// A single connection makes the connection-scoped pragmas consistent and
	// serializes small cache writes without SQLite writer lock contention.
	db.SetMaxOpenConns(1)
	_, err = db.Exec(`PRAGMA journal_mode = WAL;
PRAGMA busy_timeout = 5000;
CREATE TABLE IF NOT EXISTS responses (
    cache_key TEXT PRIMARY KEY,
    status INTEGER NOT NULL,
    headers BLOB NOT NULL,
    body BLOB NOT NULL,
    stored_at INTEGER NOT NULL
);
CREATE INDEX IF NOT EXISTS responses_stored_at ON responses (stored_at);`)
	if err != nil {
		db.Close()
		return nil, fmt.Errorf("initialize cache: %w", err)
	}
	return &Cache{db: db}, nil
}

func (c *Cache) Close() error { return c.db.Close() }

func (c *Cache) get(ctx context.Context, key string) (*cachedResponse, error) {
	var response cachedResponse
	var headers []byte
	var storedAt int64
	err := c.db.QueryRowContext(ctx,
		`SELECT status, headers, body, stored_at FROM responses WHERE cache_key = ?`,
		key,
	).Scan(&response.status, &headers, &response.body, &storedAt)
	if errors.Is(err, sql.ErrNoRows) {
		return nil, nil
	}
	if err != nil {
		return nil, err
	}
	if err := json.Unmarshal(headers, &response.header); err != nil {
		return nil, err
	}
	response.storedAt = time.UnixMilli(storedAt)
	return &response, nil
}

func (c *Cache) put(ctx context.Context, key string, response *cachedResponse) error {
	headers, err := json.Marshal(response.header)
	if err != nil {
		return err
	}
	_, err = c.db.ExecContext(ctx, `INSERT INTO responses
    (cache_key, status, headers, body, stored_at) VALUES (?, ?, ?, ?, ?)
ON CONFLICT(cache_key) DO UPDATE SET status = excluded.status,
    headers = excluded.headers, body = excluded.body, stored_at = excluded.stored_at`,
		key, response.status, headers, response.body, response.storedAt.UnixMilli())
	return err
}

// purgeBatch bounds one DELETE. The cache has a single connection, so a larger
// statement would stall the requests waiting behind it.
const purgeBatch = 200

// Purge deletes entries stored more than maxAge before now, then the oldest
// remaining entries until the database's live pages fit within maxBytes. It
// returns the number of entries deleted.
//
// SQLite reuses the pages freed here instead of returning them to the file
// system, so the file stops growing but does not shrink.
func (c *Cache) Purge(ctx context.Context, now time.Time, maxAge time.Duration, maxBytes int64) (int64, error) {
	var deleted int64
	cutoff := now.Add(-maxAge).UnixMilli()
	for {
		n, err := c.deleteOldest(ctx, cutoff, purgeBatch)
		deleted += n
		if err != nil {
			return deleted, err
		}
		if n == 0 {
			break
		}
	}
	for {
		used, err := c.usedBytes(ctx)
		if err != nil {
			return deleted, err
		}
		if used <= maxBytes {
			return deleted, nil
		}
		var rows int64
		if err := c.db.QueryRowContext(ctx, `SELECT COUNT(*) FROM responses`).Scan(&rows); err != nil {
			return deleted, err
		}
		// Estimate how many of the oldest entries account for the excess, so a
		// small overrun does not evict a whole batch.
		limit := min(max(rows*(used-maxBytes)/used, 1), purgeBatch)
		n, err := c.deleteOldest(ctx, now.UnixMilli()+1, limit)
		deleted += n
		if err != nil {
			return deleted, err
		}
		if n == 0 {
			// The table is empty; what remains is SQLite's own bookkeeping.
			return deleted, nil
		}
	}
}

// deleteOldest removes up to limit entries stored before cutoff, oldest first.
func (c *Cache) deleteOldest(ctx context.Context, cutoff, limit int64) (int64, error) {
	result, err := c.db.ExecContext(ctx, `DELETE FROM responses WHERE cache_key IN (
    SELECT cache_key FROM responses WHERE stored_at < ? ORDER BY stored_at LIMIT ?)`, cutoff, limit)
	if err != nil {
		return 0, err
	}
	return result.RowsAffected()
}

// usedBytes is the size of the pages holding data, excluding free pages which
// later writes will reuse.
func (c *Cache) usedBytes(ctx context.Context) (int64, error) {
	var pages, free, pageSize int64
	for pragma, value := range map[string]*int64{"page_count": &pages, "freelist_count": &free, "page_size": &pageSize} {
		if err := c.db.QueryRowContext(ctx, "PRAGMA "+pragma).Scan(value); err != nil {
			return 0, err
		}
	}
	return (pages - free) * pageSize, nil
}
