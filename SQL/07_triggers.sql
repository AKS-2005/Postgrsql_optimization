-- ============================================================================
-- File: 07_triggers.sql
-- Project: PostgreSQL Performance Optimization — Olist E-Commerce
-- Description: Database triggers for audit logging, data validation,
--              and automatic timestamp management.
-- Author: Database Engineer Portfolio Project
-- PostgreSQL Version: 14+
-- ============================================================================

SET search_path TO ecommerce, public;

-- ============================================================================
-- TRIGGER 1: Order Status Change Audit Log
-- Purpose: Track every order status change with old/new values and timestamp.
-- Business value: Compliance, debugging, customer service.
-- ============================================================================

-- Create the audit log table
DROP TABLE IF EXISTS order_status_audit;

CREATE TABLE order_status_audit (
    audit_id        SERIAL          PRIMARY KEY,
    order_id        VARCHAR(32)     NOT NULL,
    old_status      VARCHAR(20),
    new_status      VARCHAR(20)     NOT NULL,
    changed_at      TIMESTAMP       NOT NULL DEFAULT NOW(),
    changed_by      VARCHAR(100)    DEFAULT current_user
);

COMMENT ON TABLE order_status_audit 
    IS 'Audit trail for all order status changes — populated by trg_order_status_audit';

-- Create the trigger function
CREATE OR REPLACE FUNCTION fn_order_status_audit()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
BEGIN
    -- Only log if the status actually changed
    IF TG_OP = 'UPDATE' AND OLD.order_status IS DISTINCT FROM NEW.order_status THEN
        INSERT INTO order_status_audit (order_id, old_status, new_status)
        VALUES (NEW.order_id, OLD.order_status, NEW.order_status);
    ELSIF TG_OP = 'INSERT' THEN
        INSERT INTO order_status_audit (order_id, old_status, new_status)
        VALUES (NEW.order_id, NULL, NEW.order_status);
    END IF;
    
    RETURN NEW;
END;
$$;

COMMENT ON FUNCTION fn_order_status_audit() 
    IS 'Trigger function that logs order status changes to order_status_audit table';

-- Attach the trigger to the orders table
DROP TRIGGER IF EXISTS trg_order_status_audit ON orders;

CREATE TRIGGER trg_order_status_audit
    AFTER INSERT OR UPDATE OF order_status
    ON orders
    FOR EACH ROW
    EXECUTE FUNCTION fn_order_status_audit();

COMMENT ON TRIGGER trg_order_status_audit ON orders 
    IS 'Fires after INSERT or UPDATE of order_status to maintain audit trail';

-- ============================================================================
-- TRIGGER 2: Auto-Update last_modified Timestamp
-- Purpose: Automatically set a last_modified column on any row update.
-- Applied to: seller_stats table (as a demonstration).
-- ============================================================================

CREATE OR REPLACE FUNCTION fn_update_last_modified()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
BEGIN
    NEW.last_refreshed := NOW();
    RETURN NEW;
END;
$$;

COMMENT ON FUNCTION fn_update_last_modified() 
    IS 'Generic trigger function to update last_refreshed timestamp on row modification';

-- Apply to seller_stats table
DROP TRIGGER IF EXISTS trg_seller_stats_timestamp ON seller_stats;

CREATE TRIGGER trg_seller_stats_timestamp
    BEFORE UPDATE
    ON seller_stats
    FOR EACH ROW
    EXECUTE FUNCTION fn_update_last_modified();

COMMENT ON TRIGGER trg_seller_stats_timestamp ON seller_stats 
    IS 'Auto-updates last_refreshed timestamp when seller_stats rows are modified';

-- ============================================================================
-- TRIGGER 3: Payment Validation Trigger
-- Purpose: Prevent payments with zero or negative values from being inserted.
--          Acts as an additional defense layer beyond CHECK constraints.
-- ============================================================================

CREATE OR REPLACE FUNCTION fn_validate_payment()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
BEGIN
    -- Validate payment value
    IF NEW.payment_value <= 0 AND NEW.payment_type != 'voucher' THEN
        RAISE EXCEPTION 'Payment value must be positive for non-voucher payments. Got: % for order %',
            NEW.payment_value, NEW.order_id;
    END IF;
    
    -- Validate installments for credit card
    IF NEW.payment_type = 'credit_card' AND NEW.payment_installments < 1 THEN
        RAISE EXCEPTION 'Credit card payments must have at least 1 installment. Got: % for order %',
            NEW.payment_installments, NEW.order_id;
    END IF;
    
    RETURN NEW;
END;
$$;

COMMENT ON FUNCTION fn_validate_payment() 
    IS 'Validates payment business rules: positive values for non-vouchers, installments for credit cards';

DROP TRIGGER IF EXISTS trg_validate_payment ON order_payments;

CREATE TRIGGER trg_validate_payment
    BEFORE INSERT OR UPDATE
    ON order_payments
    FOR EACH ROW
    EXECUTE FUNCTION fn_validate_payment();

COMMENT ON TRIGGER trg_validate_payment ON order_payments 
    IS 'Validates payment data before insert/update with business-specific rules';

-- ============================================================================
-- TRIGGER 4: Review Score Summary Notification
-- Purpose: Log a notice when a very low review (score = 1) is received,
--          simulating a real-time alert system for quality monitoring.
-- ============================================================================

CREATE OR REPLACE FUNCTION fn_low_review_alert()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
BEGIN
    IF NEW.review_score = 1 THEN
        RAISE NOTICE '[ALERT] Low review score (1/5) received for order %. Review ID: %. Message: %',
            NEW.order_id,
            NEW.review_id,
            COALESCE(LEFT(NEW.review_comment_message, 100), 'No comment');
    END IF;
    
    RETURN NEW;
END;
$$;

COMMENT ON FUNCTION fn_low_review_alert() 
    IS 'Raises a NOTICE alert when a 1-star review is received for quality monitoring';

DROP TRIGGER IF EXISTS trg_low_review_alert ON order_reviews;

CREATE TRIGGER trg_low_review_alert
    AFTER INSERT
    ON order_reviews
    FOR EACH ROW
    EXECUTE FUNCTION fn_low_review_alert();

COMMENT ON TRIGGER trg_low_review_alert ON order_reviews 
    IS 'Alerts on 1-star reviews — simulates real-time quality monitoring';

-- ============================================================================
-- TRIGGER 5: Prevent Deletion of Delivered Orders
-- Purpose: Protect delivered orders from accidental deletion.
--          Only canceled orders can be deleted.
-- ============================================================================

CREATE OR REPLACE FUNCTION fn_prevent_delivered_delete()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
BEGIN
    IF OLD.order_status = 'delivered' THEN
        RAISE EXCEPTION 'Cannot delete delivered order %. Archive it instead using sp_archive_old_orders().',
            OLD.order_id;
    END IF;
    
    RETURN OLD;
END;
$$;

COMMENT ON FUNCTION fn_prevent_delivered_delete() 
    IS 'Prevents deletion of delivered orders — enforces archival policy';

DROP TRIGGER IF EXISTS trg_prevent_delivered_delete ON orders;

CREATE TRIGGER trg_prevent_delivered_delete
    BEFORE DELETE
    ON orders
    FOR EACH ROW
    EXECUTE FUNCTION fn_prevent_delivered_delete();

COMMENT ON TRIGGER trg_prevent_delivered_delete ON orders 
    IS 'Blocks deletion of delivered orders; use sp_archive_old_orders() instead';

-- ============================================================================
-- Verify all triggers
-- ============================================================================

-- SELECT 
--     trigger_name,
--     event_manipulation,
--     event_object_table,
--     action_timing
-- FROM information_schema.triggers
-- WHERE trigger_schema = 'ecommerce'
-- ORDER BY event_object_table, trigger_name;
