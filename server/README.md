# Things Self-Hosted Sync Server (`v1`)

Ultra-lightweight Go + pure-Go SQLite (`WAL`) delta-sync server designed for personal VPS Docker deployment (supports Android `things_clone`, Omarchy Linux desktop client, or any custom client).

- **Memory footprint**: ~15–25 MB RAM
- **Storage**: Single SQLite file at `/data/things_sync.db`
- **Conflict resolution**: Server monotonic sequence cursor (`serverSeq`) + row-level Last-Write-Wins (`updatedAtMs`) + soft-delete tombstones (`deletedAtMs`)
- **Real-time push**: Built-in Server-Sent Events (`GET /api/v1/events`)

## Quick Deploy on VPS (Docker)

```bash
cp .env.example .env
# Edit .env and set a strong THINGS_SYNC_TOKEN
docker compose up -d --build
curl http://127.0.0.1:8787/api/v1/health
```

---

## REST Sync Protocol v1 (for Omarchy / Desktop / Custom Clients)

All endpoints except `/api/v1/health` require:
```http
Authorization: Bearer <THINGS_SYNC_TOKEN>
```

### 1. Health Check
`GET /api/v1/health` (no auth required)
```json
{
  "status": "ok",
  "service": "things-sync-server",
  "protocol": "v1",
  "serverSeq": 12,
  "activeEntities": 8,
  "serverTimeMs": 1735450000000
}
```

### 2. Atomic Bidirectional Delta Sync (Push + Pull)
`POST /api/v1/sync`

**Request Body:**
```json
{
  "deviceId": "omarchy-desktop-01",
  "sinceSeq": 0,
  "changes": {
    "areas": [
      {
        "id": "uuid",
        "title": "工作",
        "sortOrder": 1000.0,
        "isCollapsed": false,
        "createdAtMs": 1735400000000,
        "updatedAtMs": 1735400000000,
        "deletedAtMs": null
      }
    ],
    "tags": [
      {
        "id": "uuid",
        "name": "重要",
        "sortOrder": 1000.0,
        "createdAtMs": 1735400000000,
        "updatedAtMs": 1735400000000,
        "deletedAtMs": null
      }
    ],
    "projects": [
      {
        "id": "uuid",
        "areaId": null,
        "title": "项目名称",
        "notes": "",
        "scheduleType": "anytime",
        "startDateMs": null,
        "deadlineMs": null,
        "status": "active",
        "completedAtMs": null,
        "sortOrder": 1000.0,
        "tagIds": [],
        "createdAtMs": 1735400000000,
        "updatedAtMs": 1735400000000,
        "deletedAtMs": null
      }
    ],
    "headings": [
      {
        "id": "uuid",
        "projectId": "project-uuid",
        "title": "阶段一",
        "sortOrder": 1000.0,
        "createdAtMs": 1735400000000,
        "updatedAtMs": 1735400000000,
        "deletedAtMs": null
      }
    ],
    "todos": [
      {
        "id": "uuid",
        "projectId": null,
        "areaId": null,
        "headingId": null,
        "title": "买牛奶",
        "notes": "",
        "scheduleType": "scheduled",
        "startDateMs": 1735430400000,
        "isEvening": false,
        "reminderTimeMs": 1735459200000,
        "deadlineMs": null,
        "status": "active",
        "completedAtMs": null,
        "sortOrder": 1000.0,
        "recurrenceRuleJson": null,
        "tagIds": ["tag-uuid"],
        "checklist": [
          {
            "id": "chk-uuid",
            "title": "全脂牛奶",
            "isCompleted": false,
            "sortOrder": 1000.0,
            "createdAtMs": 1735400000000,
            "updatedAtMs": 1735400000000
          }
        ],
        "createdAtMs": 1735400000000,
        "updatedAtMs": 1735400100000,
        "deletedAtMs": null
      }
    ]
  }
}
```

**Enum Values:**
- `scheduleType`: `"inbox"` | `"anytime"` | `"someday"` | `"scheduled"`
- `status`: `"active"` | `"completed"` | `"canceled"`

**Response Body:**
```json
{
  "serverSeq": 15,
  "serverTimeMs": 1735450000000,
  "accepted": 2,
  "conflictsResolved": 0,
  "changes": {
    "areas": [],
    "tags": [],
    "projects": [],
    "headings": [],
    "todos": []
  }
}
```

**Client Sync Algorithm (5 lines):**
1. Query local rows where `updatedAtMs > lastPushedAtMs` (include soft-deleted rows with `deletedAtMs != null`).
2. `POST /api/v1/sync` with `sinceSeq = lastServerSeq` and those local rows.
3. For each returned entity in `response.changes` (in order: `areas`, `tags`, `projects`, `headings`, `todos`), upsert locally if `incoming.updatedAtMs >= local.updatedAtMs` (preserving `incoming.updatedAtMs`).
4. Save `lastServerSeq = response.serverSeq` and `lastPushedAtMs = max(pushedMaxUpdatedAtMs, now)`.
5. On initial sync on a new device, pass `sinceSeq: 0` to download the entire dataset.

### 3. Full Active Snapshot (for debugging / backup)
`GET /api/v1/snapshot` (add `?includeDeleted=true` to include tombstones)

### 4. Real-Time Change Stream (SSE)
`GET /api/v1/events` (accepts `Authorization: Bearer <TOKEN>` or `?token=<TOKEN>`)
- Emits `event: change` with `data: {"seq": 16, "deviceId": "android-..."}` whenever another device pushes updates.
