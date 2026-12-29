package main

import (
	"bytes"
	"encoding/json"
	"net/http"
	"net/http/httptest"
	"testing"
)

func doSync(t *testing.T, handler http.Handler, token string, req SyncRequest) (int, SyncResponse) {
	t.Helper()
	b, err := json.Marshal(req)
	if err != nil {
		t.Fatal(err)
	}
	httpReq := httptest.NewRequest(http.MethodPost, "/api/v1/sync", bytes.NewReader(b))
	httpReq.Header.Set("Content-Type", "application/json")
	if token != "" {
		httpReq.Header.Set("Authorization", "Bearer "+token)
	}
	rec := httptest.NewRecorder()
	handler.ServeHTTP(rec, httpReq)

	var resp SyncResponse
	if rec.Code == http.StatusOK {
		if err := json.Unmarshal(rec.Body.Bytes(), &resp); err != nil {
			t.Fatalf("decode response: %v (body=%s)", err, rec.Body.String())
		}
	}
	return rec.Code, resp
}

func TestSyncServerAuthAndMultiDeviceDeltaLWW(t *testing.T) {
	const secret = "super-secret-token-123"
	srv, err := NewSyncServer(":memory:", secret)
	if err != nil {
		t.Fatal(err)
	}
	defer srv.Close()
	handler := srv.Routes()

	// 1. Health endpoint works without auth
	hRec := httptest.NewRecorder()
	handler.ServeHTTP(hRec, httptest.NewRequest(http.MethodGet, "/api/v1/health", nil))
	if hRec.Code != http.StatusOK {
		t.Fatalf("expected 200 health, got %d", hRec.Code)
	}

	// 2. Sync rejects invalid/missing Bearer token
	code, _ := doSync(t, handler, "wrong-token", SyncRequest{DeviceID: "android"})
	if code != http.StatusUnauthorized {
		t.Fatalf("expected 401 for bad token, got %d", code)
	}

	// 3. Device A (Android) pushes an Area + a Todo with checklist & tags
	areaRaw := json.RawMessage(`{"id":"area-1","title":"工作","sortOrder":1000,"isCollapsed":false,"createdAtMs":1000,"updatedAtMs":1000,"deletedAtMs":null}`)
	todoRaw := json.RawMessage(`{"id":"todo-1","areaId":"area-1","title":"部署 VPS 同步","notes":"Docker","scheduleType":"scheduled","startDateMs":1700000000000,"isEvening":true,"status":"active","sortOrder":1000,"tagIds":["tag-1"],"checklist":[{"id":"chk-1","title":"测试","isCompleted":false,"sortOrder":1000,"createdAtMs":1000,"updatedAtMs":1000}],"createdAtMs":1000,"updatedAtMs":2000,"deletedAtMs":null}`)

	code, respA := doSync(t, handler, secret, SyncRequest{
		DeviceID: "android-1",
		SinceSeq: 0,
		Changes: SyncChangeSet{
			Areas: []json.RawMessage{areaRaw},
			Todos: []json.RawMessage{todoRaw},
		},
	})
	if code != http.StatusOK || respA.Accepted != 2 || respA.ServerSeq != 2 {
		t.Fatalf("unexpected respA: code=%d accepted=%d seq=%d", code, respA.Accepted, respA.ServerSeq)
	}
	// Should NOT echo back what android-1 just pushed
	if len(respA.Changes.Todos) != 0 || len(respA.Changes.Areas) != 0 {
		t.Fatalf("expected empty echo on device A, got %+v", respA.Changes)
	}

	// 4. Device B (Omarchy desktop) pulls from seq=0 -> receives Area + Todo
	code, respB := doSync(t, handler, secret, SyncRequest{
		DeviceID: "omarchy-1",
		SinceSeq: 0,
	})
	if code != http.StatusOK || len(respB.Changes.Areas) != 1 || len(respB.Changes.Todos) != 1 {
		t.Fatalf("expected omarchy to pull 1 area & 1 todo, got %+v", respB)
	}

	// 5. Device B updates todo-1 with newer updatedAtMs=3000; Device A pushes stale updatedAtMs=2500 -> LWW keeps B's version & returns it to A
	todoFromB := json.RawMessage(`{"id":"todo-1","areaId":"area-1","title":"部署 VPS 同步（Omarchy已改）","updatedAtMs":3000,"deletedAtMs":null}`)
	code, respB2 := doSync(t, handler, secret, SyncRequest{
		DeviceID: "omarchy-1",
		SinceSeq: respB.ServerSeq,
		Changes:  SyncChangeSet{Todos: []json.RawMessage{todoFromB}},
	})
	if code != http.StatusOK || respB2.Accepted != 1 || respB2.ServerSeq != 3 {
		t.Fatalf("unexpected respB2: %+v", respB2)
	}

	staleFromA := json.RawMessage(`{"id":"todo-1","areaId":"area-1","title":"旧版本","updatedAtMs":2500,"deletedAtMs":null}`)
	code, respA2 := doSync(t, handler, secret, SyncRequest{
		DeviceID: "android-1",
		SinceSeq: respA.ServerSeq,
		Changes:  SyncChangeSet{Todos: []json.RawMessage{staleFromA}},
	})
	if code != http.StatusOK || respA2.Accepted != 0 || respA2.ConflictsResolved != 1 {
		t.Fatalf("expected conflict resolved for stale A push, got %+v", respA2)
	}
	if len(respA2.Changes.Todos) != 1 {
		t.Fatalf("expected winning server todo returned to A, got %+v", respA2.Changes.Todos)
	}
	var winner map[string]any
	_ = json.Unmarshal(respA2.Changes.Todos[0], &winner)
	if winner["title"] != "部署 VPS 同步（Omarchy已改）" {
		t.Fatalf("unexpected winner title: %v", winner["title"])
	}

	// 6. Soft-delete tombstone propagates to Omarchy and disappears from active snapshot
	deletedTodo := json.RawMessage(`{"id":"todo-1","areaId":"area-1","title":"部署 VPS 同步（Omarchy已改）","updatedAtMs":4000,"deletedAtMs":4000}`)
	code, respA3 := doSync(t, handler, secret, SyncRequest{
		DeviceID: "android-1",
		SinceSeq: respA2.ServerSeq,
		Changes:  SyncChangeSet{Todos: []json.RawMessage{deletedTodo}},
	})
	if code != http.StatusOK || respA3.Accepted != 1 {
		t.Fatalf("expected tombstone accepted, got %+v", respA3)
	}

	snapRec := httptest.NewRecorder()
	snapReq := httptest.NewRequest(http.MethodGet, "/api/v1/snapshot", nil)
	snapReq.Header.Set("Authorization", "Bearer "+secret)
	handler.ServeHTTP(snapRec, snapReq)
	var snap SnapshotResponse
	_ = json.Unmarshal(snapRec.Body.Bytes(), &snap)
	if len(snap.Data.Todos) != 0 || len(snap.Data.Areas) != 1 {
		t.Fatalf("expected 0 active todos and 1 active area in snapshot, got todos=%d areas=%d", len(snap.Data.Todos), len(snap.Data.Areas))
	}
}
