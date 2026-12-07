package notifications

import (
	"context"
	"fmt"
	"time"

	"github.com/gocql/gocql"
)

// Store keeps read marks in notification_reads_by_user (migration 013).
type Store struct {
	session *gocql.Session
}

// NewStore creates the read-mark store.
func NewStore(session *gocql.Session) *Store { return &Store{session: session} }

// ReadKeys returns the keys the user has marked read.
func (s *Store) ReadKeys(ctx context.Context, userID gocql.UUID) (map[string]bool, error) {
	iter := s.session.Query(`SELECT item_key FROM notification_reads_by_user WHERE user_id = ?`, userID).
		WithContext(ctx).Iter()
	keys := map[string]bool{}
	var key string
	for iter.Scan(&key) {
		keys[key] = true
	}
	if err := iter.Close(); err != nil {
		return nil, fmt.Errorf("read notification marks: %w", err)
	}
	return keys, nil
}

// MarkRead stores read marks. All rows share one partition, so each batch is
// a single-partition (unlogged) write.
func (s *Store) MarkRead(ctx context.Context, userID gocql.UUID, keys []string, at time.Time) error {
	const chunk = 50
	for start := 0; start < len(keys); start += chunk {
		batch := s.session.NewBatch(gocql.UnloggedBatch).WithContext(ctx)
		for _, key := range keys[start:min(start+chunk, len(keys))] {
			batch.Query(`INSERT INTO notification_reads_by_user (user_id, item_key, read_at) VALUES (?, ?, ?)`,
				userID, key, at)
		}
		if err := s.session.ExecuteBatch(batch); err != nil {
			return fmt.Errorf("mark notifications read: %w", err)
		}
	}
	return nil
}
