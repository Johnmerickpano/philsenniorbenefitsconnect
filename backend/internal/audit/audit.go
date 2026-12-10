// Package audit writes and reads the append-only audit log
// (audit_by_day, audit_by_entity, audit_by_actor). There is no update or
// delete path.
package audit

import (
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"log"
	"time"

	"github.com/Johnmerickpano/philsenniorbenefitsconnect/internal/database/schema"
	"github.com/gocql/gocql"
)

// Common actions. Free-form actions are also accepted.
const (
	ActionLoginSuccess   = "LOGIN_SUCCESS"
	ActionLoginFailed    = "LOGIN_FAILED"
	ActionLogout         = "LOGOUT"
	ActionPasswordChange = "PASSWORD_CHANGE"
)

// Manila is the timezone used for day buckets and quarter boundaries.
var Manila = func() *time.Location {
	loc, err := time.LoadLocation("Asia/Manila")
	if err != nil {
		return time.FixedZone("PHT", 8*60*60)
	}
	return loc
}()

// Event is one audit entry to be recorded.
type Event struct {
	ActorID    gocql.UUID // zero UUID for anonymous actors (failed login, public lookup)
	ActorRole  string
	Action     string
	EntityType string
	EntityID   string
	Result     schema.AuditResult
	Before     any // marshalled to JSON when not nil
	After      any
	IPAddress  string
}

// Entry is an audit entry as returned to the dashboard.
type Entry struct {
	EventID    string    `json:"event_id"`
	EventTime  time.Time `json:"event_time"`
	ActorID    string    `json:"actor_id"`
	ActorRole  string    `json:"actor_role"`
	Action     string    `json:"action"`
	EntityType string    `json:"entity_type"`
	EntityID   string    `json:"entity_id"`
	Result     string    `json:"result"`
	Before     *string   `json:"before,omitempty"`
	After      *string   `json:"after,omitempty"`
	IPAddress  *string   `json:"ip_address,omitempty"`
}

// Logger records audit events.
type Logger struct {
	session *gocql.Session
}

// NewLogger creates an audit logger.
func NewLogger(session *gocql.Session) (*Logger, error) {
	if session == nil {
		return nil, errors.New("ScyllaDB session is required")
	}
	return &Logger{session: session}, nil
}

func toJSON(value any) *string {
	if value == nil {
		return nil
	}
	raw, err := json.Marshal(value)
	if err != nil {
		return nil
	}
	text := string(raw)
	return &text
}

func optional(value string) *string {
	if value == "" {
		return nil
	}
	return &value
}

// Record writes the event to all three audit tables in one logged batch.
func (l *Logger) Record(ctx context.Context, e Event) error {
	if l == nil || l.session == nil {
		return errors.New("audit logger is not initialized")
	}
	if e.Action == "" || e.EntityType == "" {
		return errors.New("audit action and entity type are required")
	}
	if e.Result == "" {
		e.Result = schema.AuditSuccess
	}

	eventID := gocql.TimeUUID()
	eventTime := eventID.Time().UTC()
	day := eventTime.In(Manila)
	dayBucket := time.Date(day.Year(), day.Month(), day.Day(), 0, 0, 0, 0, time.UTC)
	before := toJSON(e.Before)
	after := toJSON(e.After)

	batch := l.session.NewBatch(gocql.LoggedBatch).WithContext(ctx)
	batch.Query(`INSERT INTO audit_by_day (day_bucket, event_id, event_time, actor_id, actor_role,
 action, entity_type, entity_id, result, before_json, after_json, ip_address, request_id)
 VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)`,
		dayBucket, eventID, eventTime, e.ActorID, e.ActorRole, e.Action, e.EntityType,
		e.EntityID, string(e.Result), before, after, optional(e.IPAddress), nil)
	batch.Query(`INSERT INTO audit_by_entity (entity_type, entity_id, event_id, event_time, actor_id,
 actor_role, action, result, before_json, after_json) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)`,
		e.EntityType, e.EntityID, eventID, eventTime, e.ActorID, e.ActorRole, e.Action,
		string(e.Result), before, after)
	batch.Query(`INSERT INTO audit_by_actor (actor_id, event_id, event_time, actor_role, action,
 entity_type, entity_id, result) VALUES (?, ?, ?, ?, ?, ?, ?, ?)`,
		e.ActorID, eventID, eventTime, e.ActorRole, e.Action, e.EntityType, e.EntityID, string(e.Result))

	if err := l.session.ExecuteBatch(batch); err != nil {
		return fmt.Errorf("write audit event: %w", err)
	}
	return nil
}

// MustRecord records the event and logs (but does not return) failures.
// Use it where the audited action has already happened.
func (l *Logger) MustRecord(ctx context.Context, e Event) {
	if err := l.Record(ctx, e); err != nil {
		log.Printf("audit: %v (action=%s entity=%s/%s)", err, e.Action, e.EntityType, e.EntityID)
	}
}

// sessionActions record signing in and out, not work done in the system.
var sessionActions = map[string]bool{
	ActionLoginSuccess: true, ActionLoginFailed: true, ActionLogout: true, ActionPasswordChange: true,
}

// HasRecordedWork reports whether the actor has any audit event other than
// signing in, signing out or changing their own password.
func (l *Logger) HasRecordedWork(ctx context.Context, actorID gocql.UUID) (bool, error) {
	if l == nil || l.session == nil {
		return false, errors.New("audit logger is not initialized")
	}
	iter := l.session.Query(`SELECT action FROM audit_by_actor WHERE actor_id = ?`, actorID).
		WithContext(ctx).PageSize(500).Iter()
	var action string
	for iter.Scan(&action) {
		if !sessionActions[action] {
			_ = iter.Close()
			return true, nil
		}
	}
	if err := iter.Close(); err != nil {
		return false, fmt.Errorf("check actor activity: %w", err)
	}
	return false, nil
}

// LatestEntityEvent returns the newest event with the given action recorded
// against an entity, or nil when there is none.
func (l *Logger) LatestEntityEvent(ctx context.Context, entityType, entityID, action string) (*Entry, error) {
	if l == nil || l.session == nil {
		return nil, errors.New("audit logger is not initialized")
	}
	iter := l.session.Query(`SELECT event_id, event_time, actor_id, actor_role, action, result, before_json, after_json
 FROM audit_by_entity WHERE entity_type = ? AND entity_id = ?`, entityType, entityID).WithContext(ctx).Iter()
	var (
		eventID, actorID               gocql.UUID
		eventTime                      time.Time
		actorRole, eventAction, result string
		beforeJSON, afterJSON          *string
	)
	for iter.Scan(&eventID, &eventTime, &actorID, &actorRole, &eventAction, &result, &beforeJSON, &afterJSON) {
		if eventAction == action {
			entry := &Entry{
				EventID: eventID.String(), EventTime: eventTime, ActorID: actorID.String(), ActorRole: actorRole,
				Action: eventAction, EntityType: entityType, EntityID: entityID, Result: result,
				Before: beforeJSON, After: afterJSON,
			}
			_ = iter.Close()
			return entry, nil
		}
		beforeJSON, afterJSON = nil, nil
	}
	if err := iter.Close(); err != nil {
		return nil, fmt.Errorf("read entity audit events: %w", err)
	}
	return nil, nil
}

// ListDay returns one page of a day's events, newest first.
func (l *Logger) ListDay(
	ctx context.Context,
	day time.Time,
	pageSize int,
	pagingState []byte,
) ([]Entry, []byte, error) {
	if l == nil || l.session == nil {
		return nil, nil, errors.New("audit logger is not initialized")
	}
	bucket := time.Date(day.Year(), day.Month(), day.Day(), 0, 0, 0, 0, time.UTC)

	iter := l.session.Query(`SELECT event_id, event_time, actor_id, actor_role, action, entity_type,
 entity_id, result, before_json, after_json, ip_address FROM audit_by_day WHERE day_bucket = ?`, bucket).
		WithContext(ctx).PageSize(pageSize).PageState(pagingState).Iter()

	entries := make([]Entry, 0, pageSize)
	var (
		eventID, actorID                                gocql.UUID
		eventTime                                       time.Time
		actorRole, action, entityType, entityID, result string
		beforeJSON, afterJSON, ipAddress                *string
	)
	for iter.Scan(&eventID, &eventTime, &actorID, &actorRole, &action, &entityType, &entityID,
		&result, &beforeJSON, &afterJSON, &ipAddress) {
		entries = append(entries, Entry{
			EventID: eventID.String(), EventTime: eventTime, ActorID: actorID.String(),
			ActorRole: actorRole, Action: action, EntityType: entityType, EntityID: entityID,
			Result: result, Before: beforeJSON, After: afterJSON, IPAddress: ipAddress,
		})
		beforeJSON, afterJSON, ipAddress = nil, nil, nil
	}
	next := iter.PageState()
	if err := iter.Close(); err != nil {
		return nil, nil, fmt.Errorf("list audit events: %w", err)
	}
	return entries, next, nil
}

// ListEntity returns up to limit events recorded against one entity, newest first.
// (audit_by_entity has no IP address column; ListDay includes it.)
func (l *Logger) ListEntity(ctx context.Context, entityType, entityID string, limit int) ([]Entry, error) {
	if l == nil || l.session == nil {
		return nil, errors.New("audit logger is not initialized")
	}
	iter := l.session.Query(`SELECT event_id, event_time, actor_id, actor_role, action, result, before_json, after_json
 FROM audit_by_entity WHERE entity_type = ? AND entity_id = ? LIMIT ?`, entityType, entityID, limit).WithContext(ctx).Iter()
	entries := make([]Entry, 0, limit)
	var (
		eventID, actorID          gocql.UUID
		eventTime                 time.Time
		actorRole, action, result string
		beforeJSON, afterJSON     *string
	)
	for iter.Scan(&eventID, &eventTime, &actorID, &actorRole, &action, &result, &beforeJSON, &afterJSON) {
		entries = append(entries, Entry{
			EventID: eventID.String(), EventTime: eventTime, ActorID: actorID.String(), ActorRole: actorRole,
			Action: action, EntityType: entityType, EntityID: entityID, Result: result,
			Before: beforeJSON, After: afterJSON,
		})
		beforeJSON, afterJSON = nil, nil
	}
	if err := iter.Close(); err != nil {
		return nil, fmt.Errorf("list entity audit events: %w", err)
	}
	return entries, nil
}
