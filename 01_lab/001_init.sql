-- 001_init.sql
-- Purpose: Initialize database schema (tables, keys, relationships, constraints)
-- Target DB: PostgreSQL (Supabase-compatible)
-- Run order: 001_init.sql -> 002_insert_data.sql -> 003_queries_examples.sql

CREATE TABLE app_user (
  user_id        BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  full_name      VARCHAR(120) NOT NULL,
  email          VARCHAR(255) NOT NULL UNIQUE,
  department     VARCHAR(80),
  created_at     TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE agent (
  agent_id       BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  full_name      VARCHAR(120) NOT NULL,
  email          VARCHAR(255) NOT NULL UNIQUE,
  is_active      BOOLEAN NOT NULL DEFAULT TRUE,
  hired_at       DATE
);

-- Lookup table: ticket category (e.g., Network, Hardware)
CREATE TABLE category (
  category_id    BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  name           VARCHAR(60) NOT NULL UNIQUE
);

-- Lookup table: ticket priority (e.g., Low, High)
CREATE TABLE priority (
  priority_id    BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  name           VARCHAR(20) NOT NULL UNIQUE,
  rank           INT NOT NULL UNIQUE,
  CHECK (rank >= 1)
);

-- SLA policy per priority (target response / resolution time)
CREATE TABLE sla_policy (
  sla_id               BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  priority_id          BIGINT NOT NULL UNIQUE,
  target_response_hrs  INT NOT NULL,
  target_resolution_hrs INT NOT NULL,
  CHECK (target_response_hrs > 0),
  CHECK (target_resolution_hrs > 0),
  FOREIGN KEY (priority_id) REFERENCES priority(priority_id)
);

CREATE TABLE ticket (
  ticket_id      BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  user_id        BIGINT NOT NULL,
  category_id    BIGINT NOT NULL,
  priority_id    BIGINT NOT NULL,

  title          VARCHAR(140) NOT NULL,
  description    TEXT NOT NULL,

  status         VARCHAR(20) NOT NULL DEFAULT 'Open',
  created_at     TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at     TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  resolved_at    TIMESTAMPTZ,

  -- Enforce valid status values
  CHECK (status IN ('Open', 'In Progress', 'Resolved', 'Closed')),

  -- If ticket is Resolved/Closed, resolved_at must exist; otherwise it must be NULL
  CHECK (
    (status IN ('Resolved', 'Closed') AND resolved_at IS NOT NULL)
    OR
    (status IN ('Open', 'In Progress') AND resolved_at IS NULL)
  ),

  FOREIGN KEY (user_id) REFERENCES app_user(user_id),
  FOREIGN KEY (category_id) REFERENCES category(category_id),
  FOREIGN KEY (priority_id) REFERENCES priority(priority_id)
);

-- Tracks assignment history (who worked on the ticket and when)
CREATE TABLE ticket_assignment_history (
  assignment_id  BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  ticket_id      BIGINT NOT NULL,
  agent_id       BIGINT NOT NULL,

  assigned_at    TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  unassigned_at  TIMESTAMPTZ,

  CHECK (unassigned_at IS NULL OR unassigned_at > assigned_at),

  FOREIGN KEY (ticket_id) REFERENCES ticket(ticket_id) ON DELETE CASCADE,
  FOREIGN KEY (agent_id) REFERENCES agent(agent_id)
);

-- Comments on a ticket (dependent/weak entity: cannot exist without ticket)
CREATE TABLE ticket_comment (
  comment_id     BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  ticket_id      BIGINT NOT NULL,
  author_type    VARCHAR(10) NOT NULL, -- 'USER' or 'AGENT'
  author_id      BIGINT NOT NULL,       -- refers to user_id or agent_id (not FK-enforced in this simple example)
  body           TEXT NOT NULL,
  created_at     TIMESTAMPTZ NOT NULL DEFAULT NOW(),

  CHECK (author_type IN ('USER', 'AGENT')),

  FOREIGN KEY (ticket_id) REFERENCES ticket(ticket_id) ON DELETE CASCADE
);

-- Helpful indexes for typical queries
CREATE INDEX idx_ticket_status ON ticket(status);
CREATE INDEX idx_ticket_priority ON ticket(priority_id);
CREATE INDEX idx_assignment_ticket ON ticket_assignment_history(ticket_id);
CREATE INDEX idx_comment_ticket ON ticket_comment(ticket_id);
