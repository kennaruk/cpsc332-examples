-- 003_views.sql
-- Purpose: Reusable views for reporting, dashboards, and application queries
-- Target DB: PostgreSQL (Supabase-compatible)
-- Run order: 001_init.sql -> 002_seed_data.sql -> 002_triggers.sql -> 003_views.sql -> 004_queries_examples.sql

-- ===========================================================
-- VIEW 1: vw_open_tickets_dashboard
-- A single flat view of every non-closed ticket with all
-- human-readable labels joined in (user, agent, category,
-- priority).  Ideal for the main helpdesk dashboard.
-- ===========================================================

CREATE OR REPLACE VIEW vw_open_tickets_dashboard AS
SELECT
  t.ticket_id,
  t.title,
  t.status,
  t.created_at,
  t.updated_at,
  u.full_name      AS submitted_by,
  u.department,
  c.name           AS category,
  p.name           AS priority,
  p.rank           AS priority_rank,
  a.full_name      AS assigned_agent,
  sp.target_response_hrs,
  sp.target_resolution_hrs,
  -- How long the ticket has been open
  EXTRACT(EPOCH FROM (NOW() - t.created_at)) / 3600 AS age_hours
FROM ticket t
JOIN app_user u  ON u.user_id     = t.user_id
JOIN category c  ON c.category_id = t.category_id
JOIN priority p  ON p.priority_id = t.priority_id
LEFT JOIN sla_policy sp ON sp.priority_id = p.priority_id
-- Only the current (latest, open) assignment
LEFT JOIN ticket_assignment_history ah
       ON ah.ticket_id    = t.ticket_id
      AND ah.unassigned_at IS NULL
LEFT JOIN agent a ON a.agent_id = ah.agent_id
WHERE t.status IN ('Open', 'In Progress')
ORDER BY p.rank DESC, t.created_at ASC;


-- ===========================================================
-- VIEW 2: vw_agent_workload
-- Shows each active agent alongside the number of tickets
-- currently assigned to them (open assignment rows).
-- Useful for load-balancing and capacity planning.
-- ===========================================================

CREATE OR REPLACE VIEW vw_agent_workload AS
SELECT
  a.agent_id,
  a.full_name,
  a.email,
  COUNT(ah.assignment_id) AS active_ticket_count
FROM agent a
LEFT JOIN ticket_assignment_history ah
       ON ah.agent_id     = a.agent_id
      AND ah.unassigned_at IS NULL
WHERE a.is_active = TRUE
GROUP BY a.agent_id, a.full_name, a.email
ORDER BY active_ticket_count DESC;


-- ===========================================================
-- VIEW 3: vw_sla_risk
-- Surfaces tickets that have already breached (or are close
-- to breaching) their SLA response window.
-- "at_risk"  = open longer than 80 % of the response target
-- "breached" = open longer than 100 % of the response target
-- ===========================================================

CREATE OR REPLACE VIEW vw_sla_risk AS
SELECT
  t.ticket_id,
  t.title,
  t.status,
  p.name                       AS priority,
  sp.target_response_hrs,
  ROUND(
    EXTRACT(EPOCH FROM (NOW() - t.created_at)) / 3600, 2
  )                            AS age_hours,
  CASE
    WHEN NOW() > t.created_at + (sp.target_response_hrs || ' hours')::INTERVAL
      THEN 'Breached'
    WHEN NOW() > t.created_at + (sp.target_response_hrs * 0.8 || ' hours')::INTERVAL
      THEN 'At Risk'
    ELSE 'OK'
  END                          AS sla_status,
  u.full_name                  AS submitted_by,
  u.department
FROM ticket t
JOIN priority p  ON p.priority_id = t.priority_id
JOIN sla_policy sp ON sp.priority_id = p.priority_id
JOIN app_user u  ON u.user_id = t.user_id
WHERE t.status IN ('Open', 'In Progress')
ORDER BY p.rank DESC, t.created_at ASC;


-- ===========================================================
-- VIEW 4: vw_ticket_full_history
-- Complete chronological timeline of everything that happened
-- on a ticket: status, assignments, and comments.  Useful for
-- the ticket detail / audit-trail page.
-- ===========================================================

CREATE OR REPLACE VIEW vw_ticket_full_history AS

-- Assignment events
SELECT
  ah.ticket_id,
  ah.assigned_at        AS event_time,
  'Assignment'          AS event_type,
  'Agent ' || a.full_name || ' assigned'  AS description
FROM ticket_assignment_history ah
JOIN agent a ON a.agent_id = ah.agent_id

UNION ALL

-- Unassignment events
SELECT
  ah.ticket_id,
  ah.unassigned_at,
  'Unassignment',
  'Agent ' || a.full_name || ' unassigned'
FROM ticket_assignment_history ah
JOIN agent a ON a.agent_id = ah.agent_id
WHERE ah.unassigned_at IS NOT NULL

UNION ALL

-- Comment events
SELECT
  tc.ticket_id,
  tc.created_at,
  'Comment',
  tc.author_type || ' #' || tc.author_id || ': ' || LEFT(tc.body, 80)
FROM ticket_comment tc

ORDER BY ticket_id, event_time;


-- ===========================================================
-- VIEW 5: vw_category_summary
-- High-level stats per category: total tickets, open count,
-- and average resolution time (for resolved tickets only).
-- Great for management/executive reporting.
-- ===========================================================

CREATE OR REPLACE VIEW vw_category_summary AS
SELECT
  c.category_id,
  c.name                                    AS category,
  COUNT(t.ticket_id)                        AS total_tickets,
  COUNT(t.ticket_id) FILTER (WHERE t.status IN ('Open', 'In Progress'))
                                            AS open_tickets,
  COUNT(t.ticket_id) FILTER (WHERE t.status IN ('Resolved', 'Closed'))
                                            AS resolved_tickets,
  ROUND(
    AVG(
      EXTRACT(EPOCH FROM (t.resolved_at - t.created_at)) / 3600
    ) FILTER (WHERE t.resolved_at IS NOT NULL),
    2
  )                                         AS avg_resolution_hrs
FROM category c
LEFT JOIN ticket t ON t.category_id = c.category_id
GROUP BY c.category_id, c.name
ORDER BY total_tickets DESC;
