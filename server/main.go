package main

import (
	"context"
	"crypto/subtle"
	"database/sql"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"log"
	"net/http"
	"os"
	"os/signal"
	"path/filepath"
	"strings"
	"sync"
	"syscall"
	"time"

	_ "modernc.org/sqlite"
)

var validEntityTypes = []string{"areas", "tags", "projects", "headings", "todos"}

type SyncChangeSet struct {
	Areas    []json.RawMessage `json:"areas"`
	Tags     []json.RawMessage `json:"tags"`
	Projects []json.RawMessage `json:"projects"`
	Headings []json.RawMessage `json:"headings"`
	Todos    []json.RawMessage `json:"todos"`
}

func (c *SyncChangeSet) listFor(entityType string) []json.RawMessage {
	switch entityType {
	case "areas":
		return c.Areas
	case "tags":
		return c.Tags
	case "projects":
		return c.Projects
	case "headings":
		return c.Headings
	case "todos":
		return c.Todos
	default:
		return nil
	}
}

func (c *SyncChangeSet) appendFor(entityType string, raw json.RawMessage) {
	switch entityType {
	case "areas":
		c.Areas = append(c.Areas, raw)
	case "tags":
		c.Tags = append(c.Tags, raw)
	case "projects":
		c.Projects = append(c.Projects, raw)
	case "headings":
		c.Headings = append(c.Headings, raw)
	case "todos":
		c.Todos = append(c.Todos, raw)
	}
}

func newEmptyChangeSet() SyncChangeSet {
	return SyncChangeSet{
		Areas:    []json.RawMessage{},
		Tags:     []json.RawMessage{},
		Projects: []json.RawMessage{},
		Headings: []json.RawMessage{},
		Todos:    []json.RawMessage{},
	}
}

type EntityEnvelope struct {
	ID          string `json:"id"`
	UpdatedAtMs int64  `json:"updatedAtMs"`
	DeletedAtMs *int64 `json:"deletedAtMs"`
}

type SyncRequest struct {
	DeviceID string        `json:"deviceId"`
	SinceSeq int64         `json:"sinceSeq"`
	Changes  SyncChangeSet `json:"changes"`
}

type SyncResponse struct {
	ServerSeq         int64         `json:"serverSeq"`
	ServerTimeMs      int64         `json:"serverTimeMs"`
	Accepted          int           `json:"accepted"`
	ConflictsResolved int           `json:"conflictsResolved"`
	Changes           SyncChangeSet `json:"changes"`
}

type SnapshotResponse struct {
	ServerSeq    int64         `json:"serverSeq"`
	ServerTimeMs int64         `json:"serverTimeMs"`
	Data         SyncChangeSet `json:"data"`
}

type SSEEvent struct {
	Seq      int64  `json:"seq"`
	DeviceID string `json:"deviceId"`
}

type SyncHub struct {
	mu      sync.Mutex
	clients map[chan SSEEvent]struct{}
}

func newSyncHub() *SyncHub {
	return &SyncHub{clients: make(map[chan SSEEvent]struct{})}
}

func (h *SyncHub) Subscribe() chan SSEEvent {
	ch := make(chan SSEEvent, 16)
	h.mu.Lock()
	h.clients[ch] = struct{}{}
	h.mu.Unlock()
	return ch
}

func (h *SyncHub) Unsubscribe(ch chan SSEEvent) {
	h.mu.Lock()
	delete(h.clients, ch)
	close(ch)
	h.mu.Unlock()
}

func (h *SyncHub) Broadcast(ev SSEEvent) {
	h.mu.Lock()
	defer h.mu.Unlock()
	for ch := range h.clients {
		select {
		case ch <- ev:
		default:
		}
	}
}

type SyncServer struct {
	db    *sql.DB
	token string
	hub   *SyncHub
	mu    sync.Mutex // serializes SQLite write transactions cleanly
}

func NewSyncServer(dbPath string, token string) (*SyncServer, error) {
	if strings.TrimSpace(token) == "" {
		return nil, errors.New("THINGS_SYNC_TOKEN must not be empty")
	}
	if dbPath != ":memory:" {
		if err := os.MkdirAll(filepath.Dir(dbPath), 0o755); err != nil {
			return nil, fmt.Errorf("create db dir: %w", err)
		}
	}

	dsn := dbPath
	if dbPath != ":memory:" {
		dsn = fmt.Sprintf("file:%s?_pragma=journal_mode(WAL)&_pragma=synchronous(NORMAL)&_pragma=busy_timeout(5000)", dbPath)
	}
	db, err := sql.Open("sqlite", dsn)
	if err != nil {
		return nil, fmt.Errorf("open sqlite: %w", err)
	}
	db.SetMaxOpenConns(1)

	if err := initSchema(db); err != nil {
		_ = db.Close()
		return nil, err
	}

	return &SyncServer{
		db:    db,
		token: token,
		hub:   newSyncHub(),
	}, nil
}

func (s *SyncServer) Close() error {
	return s.db.Close()
}

func initSchema(db *sql.DB) error {
	const ddl = `
CREATE TABLE IF NOT EXISTS sync_meta (
	key TEXT PRIMARY KEY,
	int_value INTEGER NOT NULL
);
INSERT OR IGNORE INTO sync_meta (key, int_value) VALUES ('current_seq', 0);

CREATE TABLE IF NOT EXISTS sync_entities (
	entity_type TEXT NOT NULL,
	id TEXT NOT NULL,
	seq INTEGER NOT NULL,
	updated_at_ms INTEGER NOT NULL,
	deleted_at_ms INTEGER,
	payload_json TEXT NOT NULL,
	last_device_id TEXT NOT NULL DEFAULT '',
	PRIMARY KEY (entity_type, id)
);
CREATE INDEX IF NOT EXISTS idx_sync_entities_seq ON sync_entities (seq);
`
	_, err := db.Exec(ddl)
	return err
}

func (s *SyncServer) Routes() http.Handler {
	mux := http.NewServeMux()
	mux.HandleFunc("/api/v1/health", s.handleHealth)
	mux.HandleFunc("/api/v1/sync", s.withAuth(s.handleSync))
	mux.HandleFunc("/api/v1/snapshot", s.withAuth(s.handleSnapshot))
	mux.HandleFunc("/api/v1/events", s.withAuth(s.handleEvents))
	return s.withCORS(mux)
}

func (s *SyncServer) withCORS(next http.Handler) http.Handler {
	return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		w.Header().Set("Access-Control-Allow-Origin", "*")
		w.Header().Set("Access-Control-Allow-Headers", "Authorization, Content-Type")
		w.Header().Set("Access-Control-Allow-Methods", "GET, POST, OPTIONS")
		if r.Method == http.MethodOptions {
			w.WriteHeader(http.StatusNoContent)
			return
		}
		next.ServeHTTP(w, r)
	})
}

func (s *SyncServer) checkToken(r *http.Request) bool {
	auth := strings.TrimSpace(r.Header.Get("Authorization"))
	var candidate string
	if strings.HasPrefix(strings.ToLower(auth), "bearer ") {
		candidate = strings.TrimSpace(auth[7:])
	} else if q := strings.TrimSpace(r.URL.Query().Get("token")); q != "" {
		// Query param fallback for EventSource/SSE clients that cannot set custom headers
		candidate = q
	}
	if len(candidate) != len(s.token) {
		return false
	}
	return subtle.ConstantTimeCompare([]byte(candidate), []byte(s.token)) == 1
}

func (s *SyncServer) withAuth(next http.HandlerFunc) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		if !s.checkToken(r) {
			writeJSON(w, http.StatusUnauthorized, map[string]string{
				"error": "unauthorized: invalid or missing Bearer token",
			})
			return
		}
		next(w, r)
	}
}

func (s *SyncServer) handleHealth(w http.ResponseWriter, r *http.Request) {
	if r.Method != http.MethodGet {
		w.WriteHeader(http.StatusMethodNotAllowed)
		return
	}
	var seq int64
	var entityCount int64
	_ = s.db.QueryRow(`SELECT int_value FROM sync_meta WHERE key = 'current_seq'`).Scan(&seq)
	_ = s.db.QueryRow(`SELECT COUNT(*) FROM sync_entities WHERE deleted_at_ms IS NULL`).Scan(&entityCount)

	writeJSON(w, http.StatusOK, map[string]any{
		"status":         "ok",
		"service":        "things-sync-server",
		"protocol":       "v1",
		"serverSeq":      seq,
		"activeEntities": entityCount,
		"serverTimeMs":   time.Now().UnixMilli(),
	})
}

func (s *SyncServer) handleSync(w http.ResponseWriter, r *http.Request) {
	if r.Method != http.MethodPost {
		w.WriteHeader(http.StatusMethodNotAllowed)
		return
	}

	body, err := io.ReadAll(io.LimitReader(r.Body, 16<<20))
	if err != nil {
		writeJSON(w, http.StatusBadRequest, map[string]string{"error": "failed to read body"})
		return
	}
	var req SyncRequest
	if err := json.Unmarshal(body, &req); err != nil {
		writeJSON(w, http.StatusBadRequest, map[string]string{"error": "invalid JSON payload"})
		return
	}
	if req.SinceSeq < 0 {
		req.SinceSeq = 0
	}

	resp, err := s.processSync(r.Context(), req)
	if err != nil {
		log.Printf("sync error: %v", err)
		writeJSON(w, http.StatusInternalServerError, map[string]string{"error": err.Error()})
		return
	}

	if resp.Accepted > 0 {
		s.hub.Broadcast(SSEEvent{Seq: resp.ServerSeq, DeviceID: req.DeviceID})
	}
	writeJSON(w, http.StatusOK, resp)
}

func (s *SyncServer) processSync(ctx context.Context, req SyncRequest) (SyncResponse, error) {
	s.mu.Lock()
	defer s.mu.Unlock()

	tx, err := s.db.BeginTx(ctx, nil)
	if err != nil {
		return SyncResponse{}, err
	}
	defer func() { _ = tx.Rollback() }()

	var currentSeq int64
	if err := tx.QueryRowContext(ctx, `SELECT int_value FROM sync_meta WHERE key = 'current_seq'`).Scan(&currentSeq); err != nil {
		return SyncResponse{}, err
	}

	accepted := 0
	conflictsResolved := 0
	// Track records written in THIS request so we don't echo them back as pulled deltas.
	writtenKeys := make(map[string]struct{})
	// Track records where server had a newer version (conflict lost by client) so we ALWAYS send the winner back.
	conflictKeys := make(map[string]struct{})

	for _, entityType := range validEntityTypes {
		items := req.Changes.listFor(entityType)
		for _, raw := range items {
			var env EntityEnvelope
			if err := json.Unmarshal(raw, &env); err != nil || strings.TrimSpace(env.ID) == "" {
				continue
			}

			var existingUpdatedAt int64
			var existingDeletedAt sql.NullInt64
			err := tx.QueryRowContext(
				ctx,
				`SELECT updated_at_ms, deleted_at_ms FROM sync_entities WHERE entity_type = ? AND id = ?`,
				entityType, env.ID,
			).Scan(&existingUpdatedAt, &existingDeletedAt)

			key := entityType + ":" + env.ID
			shouldAccept := false
			if errors.Is(err, sql.ErrNoRows) {
				shouldAccept = true
			} else if err != nil {
				return SyncResponse{}, err
			} else if env.UpdatedAtMs > existingUpdatedAt {
				shouldAccept = true
			} else if env.UpdatedAtMs == existingUpdatedAt && env.DeletedAtMs != nil && !existingDeletedAt.Valid {
				// On exact timestamp tie, soft-delete wins deterministically
				shouldAccept = true
			}

			if shouldAccept {
				currentSeq++
				var deletedVal any
				if env.DeletedAtMs != nil {
					deletedVal = *env.DeletedAtMs
				}
				_, err = tx.ExecContext(
					ctx,
					`INSERT INTO sync_entities (entity_type, id, seq, updated_at_ms, deleted_at_ms, payload_json, last_device_id)
					 VALUES (?, ?, ?, ?, ?, ?, ?)
					 ON CONFLICT(entity_type, id) DO UPDATE SET
					   seq = excluded.seq,
					   updated_at_ms = excluded.updated_at_ms,
					   deleted_at_ms = excluded.deleted_at_ms,
					   payload_json = excluded.payload_json,
					   last_device_id = excluded.last_device_id`,
					entityType, env.ID, currentSeq, env.UpdatedAtMs, deletedVal, string(raw), req.DeviceID,
				)
				if err != nil {
					return SyncResponse{}, err
				}
				accepted++
				writtenKeys[key] = struct{}{}
			} else {
				// Server version is newer -> mark for return so client converges immediately
				conflictsResolved++
				conflictKeys[key] = struct{}{}
			}
		}
	}

	if accepted > 0 {
		if _, err := tx.ExecContext(ctx, `UPDATE sync_meta SET int_value = ? WHERE key = 'current_seq'`, currentSeq); err != nil {
			return SyncResponse{}, err
		}
	}

	// Pull all changes with seq > sinceSeq (plus any LWW conflict winners)
	pulled := newEmptyChangeSet()
	emittedKeys := make(map[string]struct{})

	rows, err := tx.QueryContext(
		ctx,
		`SELECT entity_type, id, payload_json FROM sync_entities WHERE seq > ? ORDER BY seq ASC`,
		req.SinceSeq,
	)
	if err != nil {
		return SyncResponse{}, err
	}
	for rows.Next() {
		var entityType, id, payload string
		if err := rows.Scan(&entityType, &id, &payload); err != nil {
			_ = rows.Close()
			return SyncResponse{}, err
		}
		key := entityType + ":" + id
		if _, justWrote := writtenKeys[key]; justWrote {
			continue
		}
		pulled.appendFor(entityType, json.RawMessage(payload))
		emittedKeys[key] = struct{}{}
	}
	if err := rows.Close(); err != nil {
		return SyncResponse{}, err
	}

	// Ensure any conflict winners whose seq <= sinceSeq are still returned to heal the client
	for key := range conflictKeys {
		if _, already := emittedKeys[key]; already {
			continue
		}
		parts := strings.SplitN(key, ":", 2)
		var payload string
		if err := tx.QueryRowContext(
			ctx,
			`SELECT payload_json FROM sync_entities WHERE entity_type = ? AND id = ?`,
			parts[0], parts[1],
		).Scan(&payload); err == nil {
			pulled.appendFor(parts[0], json.RawMessage(payload))
		}
	}

	if err := tx.Commit(); err != nil {
		return SyncResponse{}, err
	}

	return SyncResponse{
		ServerSeq:         currentSeq,
		ServerTimeMs:      time.Now().UnixMilli(),
		Accepted:          accepted,
		ConflictsResolved: conflictsResolved,
		Changes:           pulled,
	}, nil
}

func (s *SyncServer) handleSnapshot(w http.ResponseWriter, r *http.Request) {
	if r.Method != http.MethodGet {
		w.WriteHeader(http.StatusMethodNotAllowed)
		return
	}
	includeDeleted := r.URL.Query().Get("includeDeleted") == "true"

	var currentSeq int64
	if err := s.db.QueryRow(`SELECT int_value FROM sync_meta WHERE key = 'current_seq'`).Scan(&currentSeq); err != nil {
		writeJSON(w, http.StatusInternalServerError, map[string]string{"error": err.Error()})
		return
	}

	query := `SELECT entity_type, payload_json FROM sync_entities`
	if !includeDeleted {
		query += ` WHERE deleted_at_ms IS NULL`
	}
	query += ` ORDER BY seq ASC`

	rows, err := s.db.Query(query)
	if err != nil {
		writeJSON(w, http.StatusInternalServerError, map[string]string{"error": err.Error()})
		return
	}
	defer rows.Close()

	data := newEmptyChangeSet()
	for rows.Next() {
		var entityType, payload string
		if err := rows.Scan(&entityType, &payload); err != nil {
			writeJSON(w, http.StatusInternalServerError, map[string]string{"error": err.Error()})
			return
		}
		data.appendFor(entityType, json.RawMessage(payload))
	}

	writeJSON(w, http.StatusOK, SnapshotResponse{
		ServerSeq:    currentSeq,
		ServerTimeMs: time.Now().UnixMilli(),
		Data:         data,
	})
}

func (s *SyncServer) handleEvents(w http.ResponseWriter, r *http.Request) {
	if r.Method != http.MethodGet {
		w.WriteHeader(http.StatusMethodNotAllowed)
		return
	}
	flusher, ok := w.(http.Flusher)
	if !ok {
		http.Error(w, "streaming unsupported", http.StatusInternalServerError)
		return
	}

	w.Header().Set("Content-Type", "text/event-stream")
	w.Header().Set("Cache-Control", "no-cache")
	w.Header().Set("Connection", "keep-alive")

	ch := s.hub.Subscribe()
	defer s.hub.Unsubscribe(ch)

	// Send initial hello with current seq
	var seq int64
	_ = s.db.QueryRow(`SELECT int_value FROM sync_meta WHERE key = 'current_seq'`).Scan(&seq)
	_, _ = fmt.Fprintf(w, "event: ready\ndata: {\"seq\":%d}\n\n", seq)
	flusher.Flush()

	heartbeat := time.NewTicker(25 * time.Second)
	defer heartbeat.Stop()

	for {
		select {
		case <-r.Context().Done():
			return
		case ev := <-ch:
			b, _ := json.Marshal(ev)
			_, _ = fmt.Fprintf(w, "event: change\ndata: %s\n\n", string(b))
			flusher.Flush()
		case <-heartbeat.C:
			_, _ = fmt.Fprintf(w, ": ping\n\n")
			flusher.Flush()
		}
	}
}

func writeJSON(w http.ResponseWriter, status int, v any) {
	w.Header().Set("Content-Type", "application/json; charset=utf-8")
	w.WriteHeader(status)
	_ = json.NewEncoder(w).Encode(v)
}

func main() {
	port := strings.TrimSpace(os.Getenv("PORT"))
	if port == "" {
		port = "8787"
	}
	dbPath := strings.TrimSpace(os.Getenv("DB_PATH"))
	if dbPath == "" {
		dbPath = "/data/things_sync.db"
	}
	token := strings.TrimSpace(os.Getenv("THINGS_SYNC_TOKEN"))
	if token == "" {
		log.Fatal("ERROR: THINGS_SYNC_TOKEN environment variable is required")
	}

	srv, err := NewSyncServer(dbPath, token)
	if err != nil {
		log.Fatalf("failed to initialize sync server: %v", err)
	}
	defer srv.Close()

	httpServer := &http.Server{
		Addr:              ":" + port,
		Handler:           srv.Routes(),
		ReadHeaderTimeout: 10 * time.Second,
	}

	go func() {
		sigCh := make(chan os.Signal, 1)
		signal.Notify(sigCh, syscall.SIGINT, syscall.SIGTERM)
		<-sigCh
		log.Println("shutting down things-sync-server...")
		ctx, cancel := context.WithTimeout(context.Background(), 5*time.Second)
		defer cancel()
		_ = httpServer.Shutdown(ctx)
	}()

	certFile := strings.TrimSpace(os.Getenv("TLS_CERT_FILE"))
	keyFile := strings.TrimSpace(os.Getenv("TLS_KEY_FILE"))
	if certFile != "" && keyFile != "" {
		log.Printf("things-sync-server listening on https://0.0.0.0:%s (db=%s)", port, dbPath)
		if err := httpServer.ListenAndServeTLS(certFile, keyFile); err != nil && !errors.Is(err, http.ErrServerClosed) {
			log.Fatal(err)
		}
	} else {
		log.Printf("things-sync-server listening on http://0.0.0.0:%s (db=%s)", port, dbPath)
		if err := httpServer.ListenAndServe(); err != nil && !errors.Is(err, http.ErrServerClosed) {
			log.Fatal(err)
		}
	}
}
