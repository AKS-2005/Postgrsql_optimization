-- ============================================================================
-- File: 12_backup_restore.sql
-- Project: PostgreSQL Performance Optimization — Olist E-Commerce
-- Description: Backup and restore scripts for PostgreSQL DBA operations.
--              Includes pg_dump, pg_restore, and automated backup strategies.
-- Author: Database Engineer Portfolio Project
-- PostgreSQL Version: 14+
--
-- NOTE: These are shell commands, not SQL queries.
--       Run them from the terminal/command prompt, NOT from psql.
-- ============================================================================


-- ============================================================================
-- 1. PLAIN SQL BACKUP (Human-readable, portable)
-- ============================================================================

-- Full database backup as plain SQL text
-- Creates a .sql file that can be read and executed with psql

-- Linux:
-- pg_dump -U postgres -d olist_ecommerce -F p -f /backup/olist_ecommerce_full.sql

-- Windows:
-- pg_dump -U postgres -d olist_ecommerce -F p -f C:\backup\olist_ecommerce_full.sql

-- Options explained:
--   -U postgres              : Connect as user 'postgres'
--   -d olist_ecommerce       : Database to back up
--   -F p                     : Format = plain SQL text
--   -f <path>                : Output file path


-- ============================================================================
-- 2. CUSTOM FORMAT BACKUP (Compressed, supports selective restore)
-- ============================================================================

-- Custom format backup (compressed, supports pg_restore)
-- This is the RECOMMENDED format for production backups

-- Linux:
-- pg_dump -U postgres -d olist_ecommerce -F c -Z 9 -f /backup/olist_ecommerce.backup

-- Windows:
-- pg_dump -U postgres -d olist_ecommerce -F c -Z 9 -f C:\backup\olist_ecommerce.backup

-- Options explained:
--   -F c                     : Format = custom (compressed, pg_restore compatible)
--   -Z 9                     : Maximum compression level (0-9)
--   -f <path>                : Output file path


-- ============================================================================
-- 3. SCHEMA-ONLY BACKUP (Structure without data)
-- ============================================================================

-- Backup only table definitions, indexes, constraints, views, etc.
-- Useful for: recreating the schema in a new environment

-- pg_dump -U postgres -d olist_ecommerce --schema-only -f olist_schema_only.sql

-- Schema-specific backup (only the 'ecommerce' schema):
-- pg_dump -U postgres -d olist_ecommerce -n ecommerce --schema-only -f ecommerce_schema.sql


-- ============================================================================
-- 4. DATA-ONLY BACKUP (Data without structure)
-- ============================================================================

-- Backup only INSERT statements (no CREATE TABLE, no indexes)
-- Useful for: migrating data to a pre-existing schema

-- pg_dump -U postgres -d olist_ecommerce --data-only -f olist_data_only.sql

-- With COPY instead of INSERT (faster for large datasets):
-- pg_dump -U postgres -d olist_ecommerce --data-only --column-inserts -f olist_data_inserts.sql


-- ============================================================================
-- 5. SINGLE TABLE BACKUP
-- ============================================================================

-- Backup a specific table (e.g., orders)
-- pg_dump -U postgres -d olist_ecommerce -t ecommerce.orders -f orders_backup.sql

-- Backup multiple specific tables:
-- pg_dump -U postgres -d olist_ecommerce \
--     -t ecommerce.orders \
--     -t ecommerce.order_items \
--     -t ecommerce.order_payments \
--     -f orders_related_backup.sql


-- ============================================================================
-- 6. DIRECTORY FORMAT BACKUP (Parallel backup for large databases)
-- ============================================================================

-- Directory format with parallel jobs (fastest for large databases)
-- Creates a directory with one file per table

-- pg_dump -U postgres -d olist_ecommerce -F d -j 4 -f /backup/olist_dir_backup/

-- Options explained:
--   -F d                     : Format = directory (one file per table)
--   -j 4                     : Use 4 parallel workers
--   -f <directory>           : Output directory path


-- ============================================================================
-- 7. RESTORE FROM PLAIN SQL BACKUP
-- ============================================================================

-- Restore a plain SQL backup using psql:
-- psql -U postgres -d olist_ecommerce -f olist_ecommerce_full.sql

-- Create database first if it doesn't exist:
-- createdb -U postgres olist_ecommerce
-- psql -U postgres -d olist_ecommerce -f olist_ecommerce_full.sql


-- ============================================================================
-- 8. RESTORE FROM CUSTOM FORMAT BACKUP (pg_restore)
-- ============================================================================

-- Full restore from custom format:
-- pg_restore -U postgres -d olist_ecommerce -F c olist_ecommerce.backup

-- Restore with verbose output:
-- pg_restore -U postgres -d olist_ecommerce -v olist_ecommerce.backup

-- Restore only data (skip schema creation):
-- pg_restore -U postgres -d olist_ecommerce --data-only olist_ecommerce.backup

-- Restore only schema (skip data):
-- pg_restore -U postgres -d olist_ecommerce --schema-only olist_ecommerce.backup

-- Restore specific table from backup:
-- pg_restore -U postgres -d olist_ecommerce -t orders olist_ecommerce.backup

-- Clean (drop objects before recreating):
-- pg_restore -U postgres -d olist_ecommerce --clean --if-exists olist_ecommerce.backup

-- Options explained:
--   -v                       : Verbose mode (show progress)
--   --clean                  : Drop existing objects before restore
--   --if-exists              : Don't error if objects don't exist when dropping
--   --data-only              : Restore only data
--   --schema-only            : Restore only schema
--   -t <table>               : Restore specific table


-- ============================================================================
-- 9. RESTORE FROM DIRECTORY FORMAT (Parallel restore)
-- ============================================================================

-- Parallel restore from directory backup (fastest for large databases):
-- pg_restore -U postgres -d olist_ecommerce -j 4 /backup/olist_dir_backup/


-- ============================================================================
-- 10. AUTOMATED BACKUP SCRIPT (Linux)
-- ============================================================================

-- Save this as /scripts/backup_olist.sh and add to cron:

-- #!/bin/bash
-- # ============================================================================
-- # PostgreSQL Automated Backup Script
-- # Schedule with: crontab -e
-- # Run daily at 2 AM: 0 2 * * * /scripts/backup_olist.sh
-- # ============================================================================
--
-- # Configuration
-- DB_NAME="olist_ecommerce"
-- DB_USER="postgres"
-- BACKUP_DIR="/var/backups/postgresql"
-- DATE=$(date +%Y%m%d_%H%M%S)
-- BACKUP_FILE="${BACKUP_DIR}/${DB_NAME}_${DATE}.backup"
-- LOG_FILE="${BACKUP_DIR}/backup.log"
-- RETENTION_DAYS=7
--
-- # Create backup directory if it doesn't exist
-- mkdir -p ${BACKUP_DIR}
--
-- # Perform backup
-- echo "[$(date)] Starting backup of ${DB_NAME}..." >> ${LOG_FILE}
-- pg_dump -U ${DB_USER} -d ${DB_NAME} -F c -Z 9 -f ${BACKUP_FILE} 2>> ${LOG_FILE}
--
-- # Check if backup was successful
-- if [ $? -eq 0 ]; then
--     BACKUP_SIZE=$(du -h ${BACKUP_FILE} | cut -f1)
--     echo "[$(date)] Backup completed successfully: ${BACKUP_FILE} (${BACKUP_SIZE})" >> ${LOG_FILE}
-- else
--     echo "[$(date)] ERROR: Backup failed!" >> ${LOG_FILE}
--     exit 1
-- fi
--
-- # Remove backups older than RETENTION_DAYS
-- find ${BACKUP_DIR} -name "*.backup" -mtime +${RETENTION_DAYS} -delete
-- echo "[$(date)] Cleaned up backups older than ${RETENTION_DAYS} days" >> ${LOG_FILE}


-- ============================================================================
-- 11. AUTOMATED BACKUP SCRIPT (Windows PowerShell)
-- ============================================================================

-- Save this as C:\scripts\backup_olist.ps1 and schedule with Task Scheduler:

-- # ============================================================================
-- # PostgreSQL Automated Backup Script (Windows)
-- # Schedule with Windows Task Scheduler
-- # ============================================================================
--
-- $DB_NAME = "olist_ecommerce"
-- $DB_USER = "postgres"
-- $BACKUP_DIR = "C:\backups\postgresql"
-- $DATE = Get-Date -Format "yyyyMMdd_HHmmss"
-- $BACKUP_FILE = "$BACKUP_DIR\${DB_NAME}_${DATE}.backup"
-- $RETENTION_DAYS = 7
--
-- # Create backup directory
-- New-Item -ItemType Directory -Force -Path $BACKUP_DIR | Out-Null
--
-- # Perform backup
-- Write-Host "[$(Get-Date)] Starting backup of $DB_NAME..."
-- & pg_dump -U $DB_USER -d $DB_NAME -F c -Z 9 -f $BACKUP_FILE
--
-- if ($LASTEXITCODE -eq 0) {
--     $size = (Get-Item $BACKUP_FILE).Length / 1MB
--     Write-Host "[$(Get-Date)] Backup completed: $BACKUP_FILE ($([math]::Round($size,2)) MB)"
-- } else {
--     Write-Host "[$(Get-Date)] ERROR: Backup failed!"
--     exit 1
-- }
--
-- # Remove old backups
-- Get-ChildItem $BACKUP_DIR -Filter "*.backup" |
--     Where-Object { $_.LastWriteTime -lt (Get-Date).AddDays(-$RETENTION_DAYS) } |
--     Remove-Item -Force


-- ============================================================================
-- 12. VERIFY BACKUP INTEGRITY
-- ============================================================================

-- List contents of a custom format backup (without restoring):
-- pg_restore --list olist_ecommerce.backup

-- Test restore to a temporary database:
-- createdb -U postgres olist_ecommerce_test
-- pg_restore -U postgres -d olist_ecommerce_test olist_ecommerce.backup
-- psql -U postgres -d olist_ecommerce_test -c "SELECT COUNT(*) FROM ecommerce.orders;"
-- dropdb -U postgres olist_ecommerce_test


-- ============================================================================
-- QUICK REFERENCE
-- ============================================================================

-- | Action                  | Command                                              |
-- |-------------------------|------------------------------------------------------|
-- | Full SQL backup         | pg_dump -U postgres -d olist_ecommerce -F p -f x.sql |
-- | Compressed backup       | pg_dump -U postgres -d olist_ecommerce -F c -Z 9 -f x.backup |
-- | Schema only             | pg_dump --schema-only -f schema.sql                  |
-- | Data only               | pg_dump --data-only -f data.sql                      |
-- | Single table            | pg_dump -t ecommerce.orders -f orders.sql            |
-- | Parallel backup         | pg_dump -F d -j 4 -f /backup/dir/                   |
-- | Restore (SQL)           | psql -f x.sql                                        |
-- | Restore (custom)        | pg_restore -d olist_ecommerce x.backup               |
-- | Restore (parallel)      | pg_restore -j 4 /backup/dir/                         |
-- | Verify backup           | pg_restore --list x.backup                           |
