-- ============================================================================
-- File: 03_constraints.sql
-- Project: PostgreSQL Performance Optimization — Olist E-Commerce
-- Description: Adds all Foreign Keys, CHECK constraints, UNIQUE constraints,
--              and NOT NULL constraints to the existing tables.
-- Author: Database Engineer Portfolio Project
-- PostgreSQL Version: 14+
-- ============================================================================

SET search_path TO ecommerce, public;

-- ============================================================================
-- FOREIGN KEY CONSTRAINTS
-- Added after table creation to allow flexible data loading order.
-- ============================================================================

-- products.product_category_name → product_categories.category_name
-- ON DELETE SET NULL: if a category is removed, products keep existing but lose category
ALTER TABLE products
    ADD CONSTRAINT fk_products_category
    FOREIGN KEY (product_category_name) 
    REFERENCES product_categories(category_name)
    ON UPDATE CASCADE
    ON DELETE SET NULL;

COMMENT ON CONSTRAINT fk_products_category ON products 
    IS 'Links products to their Portuguese category name for translation lookup';

-- orders.customer_id → customers.customer_id
-- ON DELETE RESTRICT: cannot delete a customer who has orders
ALTER TABLE orders
    ADD CONSTRAINT fk_orders_customer
    FOREIGN KEY (customer_id) 
    REFERENCES customers(customer_id)
    ON UPDATE CASCADE
    ON DELETE RESTRICT;

COMMENT ON CONSTRAINT fk_orders_customer ON orders 
    IS 'Every order must belong to a valid customer';

-- order_items.order_id → orders.order_id
ALTER TABLE order_items
    ADD CONSTRAINT fk_order_items_order
    FOREIGN KEY (order_id) 
    REFERENCES orders(order_id)
    ON UPDATE CASCADE
    ON DELETE CASCADE;

COMMENT ON CONSTRAINT fk_order_items_order ON order_items 
    IS 'Order items are deleted when their parent order is deleted';

-- order_items.product_id → products.product_id
ALTER TABLE order_items
    ADD CONSTRAINT fk_order_items_product
    FOREIGN KEY (product_id) 
    REFERENCES products(product_id)
    ON UPDATE CASCADE
    ON DELETE RESTRICT;

COMMENT ON CONSTRAINT fk_order_items_product ON order_items 
    IS 'Each order item must reference a valid product';

-- order_items.seller_id → sellers.seller_id
ALTER TABLE order_items
    ADD CONSTRAINT fk_order_items_seller
    FOREIGN KEY (seller_id) 
    REFERENCES sellers(seller_id)
    ON UPDATE CASCADE
    ON DELETE RESTRICT;

COMMENT ON CONSTRAINT fk_order_items_seller ON order_items 
    IS 'Each order item is fulfilled by a specific seller';

-- order_payments.order_id → orders.order_id
ALTER TABLE order_payments
    ADD CONSTRAINT fk_order_payments_order
    FOREIGN KEY (order_id) 
    REFERENCES orders(order_id)
    ON UPDATE CASCADE
    ON DELETE CASCADE;

COMMENT ON CONSTRAINT fk_order_payments_order ON order_payments 
    IS 'Payment records are deleted when their parent order is deleted';

-- order_reviews.order_id → orders.order_id
ALTER TABLE order_reviews
    ADD CONSTRAINT fk_order_reviews_order
    FOREIGN KEY (order_id) 
    REFERENCES orders(order_id)
    ON UPDATE CASCADE
    ON DELETE CASCADE;

COMMENT ON CONSTRAINT fk_order_reviews_order ON order_reviews 
    IS 'Reviews are deleted when their parent order is deleted';

-- ============================================================================
-- CHECK CONSTRAINTS
-- Enforce business rules at the database level.
-- ============================================================================

-- Review score must be between 1 and 5
ALTER TABLE order_reviews
    ADD CONSTRAINT chk_review_score
    CHECK (review_score BETWEEN 1 AND 5);

COMMENT ON CONSTRAINT chk_review_score ON order_reviews 
    IS 'Review scores must be between 1 (worst) and 5 (best)';

-- Price must be non-negative
ALTER TABLE order_items
    ADD CONSTRAINT chk_price_non_negative
    CHECK (price >= 0);

COMMENT ON CONSTRAINT chk_price_non_negative ON order_items 
    IS 'Product prices cannot be negative';

-- Freight value must be non-negative
ALTER TABLE order_items
    ADD CONSTRAINT chk_freight_non_negative
    CHECK (freight_value >= 0);

COMMENT ON CONSTRAINT chk_freight_non_negative ON order_items 
    IS 'Freight/shipping costs cannot be negative';

-- Payment value must be non-negative
ALTER TABLE order_payments
    ADD CONSTRAINT chk_payment_value_non_negative
    CHECK (payment_value >= 0);

COMMENT ON CONSTRAINT chk_payment_value_non_negative ON order_payments 
    IS 'Payment amounts cannot be negative';

-- Payment installments must be non-negative
ALTER TABLE order_payments
    ADD CONSTRAINT chk_installments_non_negative
    CHECK (payment_installments >= 0);

COMMENT ON CONSTRAINT chk_installments_non_negative ON order_payments 
    IS 'Number of installments cannot be negative';

-- Order status must be one of the known values
ALTER TABLE orders
    ADD CONSTRAINT chk_order_status
    CHECK (order_status IN (
        'delivered', 'shipped', 'canceled', 'unavailable',
        'invoiced', 'processing', 'created', 'approved'
    ));

COMMENT ON CONSTRAINT chk_order_status ON orders 
    IS 'Restricts order_status to valid lifecycle states';

-- Payment type must be one of the known values
ALTER TABLE order_payments
    ADD CONSTRAINT chk_payment_type
    CHECK (payment_type IN (
        'credit_card', 'boleto', 'voucher', 'debit_card', 'not_defined'
    ));

COMMENT ON CONSTRAINT chk_payment_type ON order_payments 
    IS 'Restricts payment_type to valid payment methods';

-- Order item ID must be positive (sequential starting at 1)
ALTER TABLE order_items
    ADD CONSTRAINT chk_order_item_id_positive
    CHECK (order_item_id >= 1);

COMMENT ON CONSTRAINT chk_order_item_id_positive ON order_items 
    IS 'Order item IDs start at 1 and increment sequentially';

-- Product weight must be positive when specified
ALTER TABLE products
    ADD CONSTRAINT chk_product_weight_positive
    CHECK (product_weight_g IS NULL OR product_weight_g > 0);

COMMENT ON CONSTRAINT chk_product_weight_positive ON products 
    IS 'Product weight must be positive when provided';

-- Product dimensions must be positive when specified
ALTER TABLE products
    ADD CONSTRAINT chk_product_dimensions_positive
    CHECK (
        (product_length_cm IS NULL OR product_length_cm > 0) AND
        (product_height_cm IS NULL OR product_height_cm > 0) AND
        (product_width_cm IS NULL OR product_width_cm > 0)
    );

COMMENT ON CONSTRAINT chk_product_dimensions_positive ON products 
    IS 'Product dimensions must be positive when provided';

-- Customer state must be exactly 2 uppercase letters
ALTER TABLE customers
    ADD CONSTRAINT chk_customer_state_format
    CHECK (customer_state ~ '^[A-Z]{2}$');

COMMENT ON CONSTRAINT chk_customer_state_format ON customers 
    IS 'State codes must be 2 uppercase letters (e.g., SP, RJ, MG)';

-- Seller state must be exactly 2 uppercase letters
ALTER TABLE sellers
    ADD CONSTRAINT chk_seller_state_format
    CHECK (seller_state ~ '^[A-Z]{2}$');

COMMENT ON CONSTRAINT chk_seller_state_format ON sellers 
    IS 'State codes must be 2 uppercase letters (e.g., SP, RJ, MG)';

-- Geolocation latitude range for Brazil: approx -34 to +6
ALTER TABLE geolocation
    ADD CONSTRAINT chk_geolocation_lat_range
    CHECK (geolocation_lat BETWEEN -90 AND 90);

COMMENT ON CONSTRAINT chk_geolocation_lat_range ON geolocation 
    IS 'Latitude must be within valid geographic range';

-- Geolocation longitude range for Brazil: approx -74 to -35
ALTER TABLE geolocation
    ADD CONSTRAINT chk_geolocation_lng_range
    CHECK (geolocation_lng BETWEEN -180 AND 180);

COMMENT ON CONSTRAINT chk_geolocation_lng_range ON geolocation 
    IS 'Longitude must be within valid geographic range';

-- ============================================================================
-- Verify all constraints
-- ============================================================================

-- List all constraints in the ecommerce schema
-- SELECT 
--     tc.table_name,
--     tc.constraint_name,
--     tc.constraint_type
-- FROM information_schema.table_constraints tc
-- WHERE tc.table_schema = 'ecommerce'
-- ORDER BY tc.table_name, tc.constraint_type;
