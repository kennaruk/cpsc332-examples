-- 002_triggers.sql
-- Purpose: Database triggers to enforce business rules and automate bookkeeping
-- Target DB: PostgreSQL (Supabase-compatible)
-- Run order: 001_init.sql -> 002_seed_data.sql -> 002_triggers.sql -> 003_views.sql -> 004_queries_examples.sql

-- ===========================================================
-- TRIGGER 1: Auto-update ticket.updated_at on any row change
-- ===========================================================
-- Keeps the updated_at timestamp accurate without requiring
-- the application layer to remember to set it manually.

CREATE OR REPLACE FUNCTION fn_ticket_set_updated_at()
RETURNS TRIGGER LANGUAGE plpgsql AS $$
BEGIN
  NEW.updated_at := NOW();
  RETURN NEW;
END;
$$;

CREATE TRIGGER trg_ticket_updated_at
  BEFORE UPDATE ON ticket
  FOR EACH ROW
  EXECUTE FUNCTION fn_ticket_set_updated_at();


-- ===========================================================
-- TRIGGER 2: Auto-set resolved_at when ticket status becomes
--            'Resolved' or 'Closed', and clear it if reverted
-- ===========================================================
-- Ensures the resolved_at column stays consistent with the
-- status column without relying on the caller to pass the timestamp.

CREATE OR REPLACE FUNCTION fn_ticket_manage_resolved_at()
RETURNS TRIGGER LANGUAGE plpgsql AS $$
BEGIN
  -- Status moving TO a terminal state: stamp resolved_at
  IF NEW.status IN ('Resolved', 'Closed') AND OLD.status NOT IN ('Resolved', 'Closed') THEN
    NEW.resolved_at := NOW();

  -- Status reverting FROM a terminal state: clear resolved_at
  ELSIF NEW.status IN ('Open', 'In Progress') AND OLD.status IN ('Resolved', 'Closed') THEN
    NEW.resolved_at := NULL;
  END IF;

  RETURN NEW;
END;
$$;

CREATE TRIGGER trg_ticket_resolved_at
  BEFORE UPDATE ON ticket
  FOR EACH ROW
  WHEN (OLD.status IS DISTINCT FROM NEW.status)
  EXECUTE FUNCTION fn_ticket_manage_resolved_at();


-- ===========================================================
-- TRIGGER 3: Auto-close previous open assignment when a new
--            one is inserted for the same ticket
-- ===========================================================
-- Ensures only one agent is "actively assigned" at a time
-- (unassigned_at IS NULL).  When a new assignment row is
-- inserted, any existing open assignment for that ticket is
-- closed automatically.

CREATE OR REPLACE FUNCTION fn_close_previous_assignment()
RETURNS TRIGGER LANGUAGE plpgsql AS $$
BEGIN
  UPDATE ticket_assignment_history
  SET    unassigned_at = NOW()
  WHERE  ticket_id     = NEW.ticket_id
    AND  unassigned_at IS NULL
    AND  assignment_id != NEW.assignment_id;

  RETURN NEW;
END;
$$;

CREATE TRIGGER trg_close_previous_assignment
  AFTER INSERT ON ticket_assignment_history
  FOR EACH ROW
  EXECUTE FUNCTION fn_close_previous_assignment();


-- ===========================================================
-- TRIGGER 4: Prevent adding comments to Closed tickets
-- ===========================================================
-- A 'Closed' ticket should be immutable.  This trigger raises
-- an exception if someone tries to insert a comment on one.

CREATE OR REPLACE FUNCTION fn_block_comment_on_closed_ticket()
RETURNS TRIGGER LANGUAGE plpgsql AS $$
DECLARE
  v_status VARCHAR(20);
BEGIN
  SELECT status INTO v_status
  FROM   ticket
  WHERE  ticket_id = NEW.ticket_id;

  IF v_status = 'Closed' THEN
    RAISE EXCEPTION
      'Cannot add a comment to a Closed ticket (ticket_id = %)', NEW.ticket_id;
  END IF;

  RETURN NEW;
END;
$$;

CREATE TRIGGER trg_block_comment_on_closed
  BEFORE INSERT ON ticket_comment
  FOR EACH ROW
  EXECUTE FUNCTION fn_block_comment_on_closed_ticket();
