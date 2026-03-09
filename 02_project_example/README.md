# Helpdesk Ticket System — SQL Migrations

A fully-relational helpdesk database schema built for **PostgreSQL / Supabase**.  
It tracks users, agents, support tickets, SLA policies, assignment history, and comments.

---

## Run Order

| File | Purpose |
|------|---------|
| [`001_init.sql`](001_init.sql) | Create all tables, constraints, and indexes |
| [`002_seed_data.sql`](002_seed_data.sql) | Insert sample/seed data |
| [`002_triggers.sql`](002_triggers.sql) | Add triggers for automation & business rules |
| [`003_views.sql`](003_views.sql) | Create reporting and dashboard views |
| [`004_queries_example.sql`](004_queries_example.sql) | Example SELECT / UPDATE / DELETE queries |

> Additional deep-dives are in [`docs/`](docs/).

---

## Entity-Relationship Diagram

```mermaid
erDiagram
    APP_USER {
        bigint user_id PK
        varchar full_name
        varchar email
        varchar department
        timestamptz created_at
    }

    AGENT {
        bigint agent_id PK
        varchar full_name
        varchar email
        boolean is_active
        date hired_at
    }

    CATEGORY {
        bigint category_id PK
        varchar name
    }

    PRIORITY {
        bigint priority_id PK
        varchar name
        int rank
    }

    SLA_POLICY {
        bigint sla_id PK
        bigint priority_id FK
        int target_response_hrs
        int target_resolution_hrs
    }

    TICKET {
        bigint ticket_id PK
        bigint user_id FK
        bigint category_id FK
        bigint priority_id FK
        varchar title
        text description
        varchar status
        timestamptz created_at
        timestamptz updated_at
        timestamptz resolved_at
    }

    TICKET_ASSIGNMENT_HISTORY {
        bigint assignment_id PK
        bigint ticket_id FK
        bigint agent_id FK
        timestamptz assigned_at
        timestamptz unassigned_at
    }

    TICKET_COMMENT {
        bigint comment_id PK
        bigint ticket_id FK
        varchar author_type
        bigint author_id
        text body
        timestamptz created_at
    }

    APP_USER        ||--o{ TICKET                      : "submits"
    CATEGORY        ||--o{ TICKET                      : "classifies"
    PRIORITY        ||--o{ TICKET                      : "ranks"
    PRIORITY        ||--||  SLA_POLICY                 : "governs"
    TICKET          ||--o{ TICKET_ASSIGNMENT_HISTORY   : "assigned via"
    AGENT           ||--o{ TICKET_ASSIGNMENT_HISTORY   : "handles"
    TICKET          ||--o{ TICKET_COMMENT              : "has"
```

---

## Triggers (`002_triggers.sql`)

| Trigger | Table | Event | What it does |
|---------|-------|-------|--------------|
| `trg_ticket_updated_at` | `ticket` | `BEFORE UPDATE` | Stamps `updated_at = NOW()` automatically |
| `trg_ticket_resolved_at` | `ticket` | `BEFORE UPDATE` (status change) | Sets `resolved_at` when status → Resolved/Closed; clears it on revert |
| `trg_close_previous_assignment` | `ticket_assignment_history` | `AFTER INSERT` | Closes any existing open assignment so only one agent is active per ticket |
| `trg_block_comment_on_closed` | `ticket_comment` | `BEFORE INSERT` | Raises an exception if the target ticket is `'Closed'` |

---

## Views (`003_views.sql`)

| View | Description |
|------|-------------|
| `vw_open_tickets_dashboard` | All open/in-progress tickets with joined user, agent, category, priority, and age in hours |
| `vw_agent_workload` | Active agents ranked by number of currently assigned tickets |
| `vw_sla_risk` | Open tickets colour-coded as **OK / At Risk / Breached** against their SLA response target |
| `vw_ticket_full_history` | Unified chronological event stream (assignments + unassignments + comments) per ticket |
| `vw_category_summary` | Per-category totals and average resolution time for executive reporting |

---

## Schema Overview (flow)

```mermaid
flowchart TD
    U[app_user] -->|submits| T[ticket]
    C[category] -->|classifies| T
    P[priority] -->|ranks| T
    P -->|governs| SLA[sla_policy]
    T -->|assigned via| AH[ticket_assignment_history]
    AG[agent] -->|handles| AH
    T -->|has| COM[ticket_comment]

    subgraph Automation
        TRG1(trg_ticket_updated_at)
        TRG2(trg_ticket_resolved_at)
        TRG3(trg_close_previous_assignment)
        TRG4(trg_block_comment_on_closed)
    end

    T -.->|BEFORE UPDATE| TRG1
    T -.->|BEFORE UPDATE status| TRG2
    AH -.->|AFTER INSERT| TRG3
    COM -.->|BEFORE INSERT| TRG4
```

---

## Quick Start

```sql
-- Run in order inside psql or the Supabase SQL editor
\i 001_init.sql
\i 002_seed_data.sql
\i 002_triggers.sql
\i 003_views.sql
\i 004_queries_example.sql
```

---

## Docs

Extended documentation lives in [`docs/`](docs/):

| File | Contents |
|------|---------|
| `docs/schema.md` | Detailed column-level notes and constraint explanations |
| `docs/triggers.md` | Trigger logic walk-through with example scenarios |
| `docs/views.md` | View query explanations and sample output |
| `docs/sla.md` | SLA policy design and breach-detection logic |
