-- ============================================================================
-- File: 01_create_database.sql
-- Project: PostgreSQL Performance Optimization — Olist E-Commerce
-- Description: Creates the database and schema for the Olist e-commerce project.
-- Author: Database Engineer Portfolio Project
-- PostgreSQL Version: 14+
-- ============================================================================

-- ============================================================================
-- STEP 1: Create the database
-- Run this connected to the default 'postgres' database as a superuser.
-- ============================================================================

-- Drop database if it exists (WARNING: destroys all data)
-- DROP DATABASE IF EXISTS olist_ecommerce;

CREATE DATABASE olist_ecommerce
    WITH 
    OWNER = postgres
    ENCODING = 'UTF8'
    LC_COLLATE = 'en_US.UTF-8'
    LC_CTYPE = 'en_US.UTF-8'
    TABLESPACE = pg_default
    CONNECTION LIMIT = -1
    IS_TEMPLATE = False;

COMMENT ON DATABASE olist_ecommerce IS 'Olist Brazilian E-Commerce dataset — PostgreSQL Performance Optimization Project';

-- ============================================================================
-- STEP 2: Connect to the new database and create schema
-- After creating the database, connect to it:
--   \c olist_ecommerce
-- ============================================================================

-- Create a dedicated schema for better organization
CREATE SCHEMA IF NOT EXISTS ecommerce;

-- Set the default search path so we don't have to prefix every table
SET search_path TO ecommerce, public;

-- Alternatively, set it permanently for the current user:
-- ALTER DATABASE olist_ecommerce SET search_path TO ecommerce, public;

COMMENT ON SCHEMA ecommerce IS 'Schema containing all Olist e-commerce tables, views, and functions';

-- ============================================================================
-- STEP 3: Create extension(s) used by the project
-- ============================================================================

-- pg_trgm is useful for fuzzy text search (used in some optimization examples)
CREATE EXTENSION IF NOT EXISTS pg_trgm;

-- pg_stat_statements tracks query execution statistics (used in monitoring)
-- NOTE: This extension requires adding 'pg_stat_statements' to 
-- shared_preload_libraries in postgresql.conf and restarting PostgreSQL.
-- CREATE EXTENSION IF NOT EXISTS pg_stat_statements;

-- ============================================================================
-- STEP 4: Verify setup
-- ============================================================================

-- List schemas
-- SELECT schema_name FROM information_schema.schemata WHERE schema_name = 'ecommerce';

-- Confirm current search path
-- SHOW search_path;
