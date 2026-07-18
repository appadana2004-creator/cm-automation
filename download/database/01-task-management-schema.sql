-- ============================================================
-- CM Automation - Database Schema
-- Module: Task Management (مدیریت وظایف)
-- Database: PostgreSQL 16+
-- Encoding: UTF-8
-- ============================================================
-- This schema covers the Task Management module and its
-- dependencies (organizations, users, projects) that are
-- required for the task module to function.
-- ============================================================

-- ============================================================
-- Extensions
-- ============================================================
CREATE EXTENSION IF NOT EXISTS "uuid-ossp";      -- UUID generation
CREATE EXTENSION IF NOT EXISTS "pgcrypto";        -- Additional crypto functions
CREATE EXTENSION IF NOT EXISTS "pg_trgm";         -- Trigram similarity for fuzzy search

-- ============================================================
-- Enumerated Types
-- ============================================================

-- Organization types
CREATE TYPE organization_type AS ENUM (
    'contractor',       -- پیمانکار
    'consultant',       -- مهندس مشاور
    'employer',         -- کارفرما
    'epc',              -- EPC
    'subcontractor',    -- پیمانکار جزء
    'custom'            -- سایر
);

-- User status
CREATE TYPE user_status AS ENUM (
    'active',           -- فعال
    'inactive',         -- غیرفعال
    'invited'           -- دعوت‌شده
);

-- Project status
CREATE TYPE project_status AS ENUM (
    'planning',         -- برنامه‌ریزی
    'active',           -- فعال
    'on_hold',          -- متوقف
    'completed',        -- تکمیل شده
    'cancelled'         -- لغو شده
);

-- Project roles (default roles per project)
CREATE TYPE project_role AS ENUM (
    'project_manager',          -- مدیر پروژه
    'site_manager',             -- سرپرست کارگاه
    'technical_office',         -- کارشناس دفتر فنی
    'execution_engineer',       -- کارشناس اجرا
    'electrical_engineer',      -- کارشناس برق
    'mechanical_engineer',      -- کارشناس مکانیک
    'custom'                    -- سفارشی
);

-- Task status (Kanban columns)
CREATE TYPE task_status AS ENUM (
    'backlog',           -- عقب‌مانده
    'todo',              -- در انتظار
    'in_progress',       -- در حال انجام
    'review',            -- در حال بازبینی
    'done',              -- انجام شده
    'blocked'            -- مسدود
);

-- Task priority
CREATE TYPE task_priority AS ENUM (
    'low',               -- کم
    'medium',            -- متوسط
    'high',              -- بالا
    'critical'           -- بحرانی
);

-- Task member role (role of a person within a specific task)
CREATE TYPE task_member_role AS ENUM (
    'owner',             -- مسئول
    'contributor',       -- همکار
    'reviewer',          -- بازبین
    'approver',          -- تأییدکننده
    'observer'           -- ناظر
);

-- Workflow step status
CREATE TYPE wf_step_status AS ENUM (
    'done',              -- انجام شده
    'current',           -- در حال انجام
    'pending'            -- در انتظار
);

-- Task comment type
CREATE TYPE task_comment_type AS ENUM (
    'comment',           -- نظر عادی
    'system',            -- سیستمی (تغییر وضعیت و ...)
    'approval'           -- تأیید/رد
);

-- Task activity type (for activity log / audit trail)
CREATE TYPE task_activity_type AS ENUM (
    'created',           -- ایجاد وظیفه
    'updated',           -- ویرایش وظیفه
    'status_changed',    -- تغییر وضعیت
    'priority_changed',  -- تغییر اولویت
    'assigned',          -- تخصیص عضو
    'unassigned',        -- حذف عضو
    'commented',         -- افزودن نظر
    'subtask_added',     -- افزودن زیروظیفه
    'subtask_completed', -- تکمیل زیروظیفه
    'time_logged',       -- ثبت زمان
    'attachment_added',  -- افزودن پیوست
    'attachment_removed',-- حذف پیوست
    'completed',         -- تکمیل وظیفه
    'reopened',          -- بازگشایی وظیفه
    'deleted'            -- حذف وظیفه
);

-- Time log source (how time was recorded)
CREATE TYPE time_log_source AS ENUM (
    'manual',            -- ورود دستی
    'timer',             -- تایمر خودکار
    'import'             -- ایمپورت
);

-- ============================================================
-- 1. Organizations (سازمان‌ها)
-- ============================================================
CREATE TABLE organizations (
    id              UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    name            VARCHAR(200) NOT NULL,
    type            organization_type NOT NULL DEFAULT 'contractor',
    logo_url        VARCHAR(500),
    address         TEXT,
    phone           VARCHAR(20),
    email           VARCHAR(100),
    national_id     VARCHAR(20),          -- شناسه ملی / کدملی
    registration_number VARCHAR(50),      -- شماره ثبت
    is_active       BOOLEAN NOT NULL DEFAULT TRUE,
    created_at      TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at      TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    deleted_at      TIMESTAMPTZ           -- soft delete

    -- Constraints
    CONSTRAINT uq_organizations_national_id UNIQUE (national_id) WHERE national_id IS NOT NULL
);

-- Indexes
CREATE INDEX idx_organizations_type ON organizations (type) WHERE deleted_at IS NULL;
CREATE INDEX idx_organizations_name_trgm ON organizations USING gin (name gin_trgm_ops) WHERE deleted_at IS NULL;

-- Trigger: updated_at
CREATE OR REPLACE FUNCTION update_updated_at()
RETURNS TRIGGER AS $$
BEGIN
    NEW.updated_at = NOW();
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER trg_organizations_updated
    BEFORE UPDATE ON organizations
    FOR EACH ROW EXECUTE FUNCTION update_updated_at();

-- ============================================================
-- 2. Users (کاربران)
-- ============================================================
CREATE TABLE users (
    id                  UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    name                VARCHAR(100) NOT NULL,           -- نام و نام خانوادگی
    email               VARCHAR(100) NOT NULL,
    phone               VARCHAR(20),
    avatar_url          VARCHAR(500),
    default_role        project_role NOT NULL DEFAULT 'execution_engineer',
    organization_id     UUID NOT NULL REFERENCES organizations(id),
    department          VARCHAR(100),                     -- دپارتمان
    status              user_status NOT NULL DEFAULT 'invited',
    productivity_score  INTEGER NOT NULL DEFAULT 0 CHECK (productivity_score BETWEEN 0 AND 100),
    last_seen_at        TIMESTAMPTZ,
    -- Keycloak integration
    keycloak_id         VARCHAR(100) UNIQUE,             -- Keycloak user ID
    -- Metadata
    preferences         JSONB NOT NULL DEFAULT '{}',     -- user-specific settings
    created_at          TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at          TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    deleted_at          TIMESTAMPTZ                       -- soft delete

    -- Constraints
    CONSTRAINT uq_users_email UNIQUE (email) WHERE deleted_at IS NULL
);

-- Indexes
CREATE INDEX idx_users_organization ON users (organization_id) WHERE deleted_at IS NULL;
CREATE INDEX idx_users_status ON users (status) WHERE deleted_at IS NULL;
CREATE INDEX idx_users_name_trgm ON users USING gin (name gin_trgm_ops) WHERE deleted_at IS NULL;
CREATE INDEX idx_users_keycloak ON users (keycloak_id) WHERE keycloak_id IS NOT NULL;

CREATE TRIGGER trg_users_updated
    BEFORE UPDATE ON users
    FOR EACH ROW EXECUTE FUNCTION update_updated_at();

-- ============================================================
-- 3. Projects (پروژه‌ها)
-- ============================================================
CREATE TABLE projects (
    id              UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    name            VARCHAR(200) NOT NULL,
    code            VARCHAR(50) NOT NULL,                 -- کد پروژه (مثال: PA-1402-01)
    description     TEXT,
    status          project_status NOT NULL DEFAULT 'planning',
    organization_id UUID NOT NULL REFERENCES organizations(id),
    client          VARCHAR(200) NOT NULL,                -- کارفرما
    consultant      VARCHAR(200),                         -- مهندس مشاور
    contractor      VARCHAR(200),                         -- پیمانکار
    start_date      DATE NOT NULL,                        -- تاریخ شروع (شمسی YYYY/MM/DD)
    end_date        DATE NOT NULL,                        -- تاریخ پایان (شمسی)
    progress        INTEGER NOT NULL DEFAULT 0 CHECK (progress BETWEEN 0 AND 100),
    budget          BIGINT NOT NULL DEFAULT 0,            -- بودجه به ریال
    spent_budget    BIGINT NOT NULL DEFAULT 0,            -- بودجه مصرف‌شده
    location        VARCHAR(500),
    manager_id      UUID REFERENCES users(id),            -- مدیر پروژه
    team_size       INTEGER NOT NULL DEFAULT 0,
    open_tasks      INTEGER NOT NULL DEFAULT 0,           -- cached count
    overdue_tasks   INTEGER NOT NULL DEFAULT 0,           -- cached count
    tags            JSONB NOT NULL DEFAULT '[]',           -- آرایه تگ
    cover_image_url VARCHAR(500),
    -- Metadata
    created_by      UUID REFERENCES users(id),
    created_at      TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at      TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    deleted_at      TIMESTAMPTZ                           -- soft delete

    -- Constraints
    CONSTRAINT uq_projects_code_org UNIQUE (code, organization_id) WHERE deleted_at IS NULL,
    CONSTRAINT chk_projects_dates CHECK (end_date > start_date)
);

-- Indexes
CREATE INDEX idx_projects_organization ON projects (organization_id) WHERE deleted_at IS NULL;
CREATE INDEX idx_projects_status ON projects (status) WHERE deleted_at IS NULL;
CREATE INDEX idx_projects_manager ON projects (manager_id) WHERE deleted_at IS NULL AND manager_id IS NOT NULL;
CREATE INDEX idx_projects_name_trgm ON projects USING gin (name gin_trgm_ops) WHERE deleted_at IS NULL;
CREATE INDEX idx_projects_tags ON projects USING gin (tags) WHERE deleted_at IS NULL;

CREATE TRIGGER trg_projects_updated
    BEFORE UPDATE ON projects
    FOR EACH ROW EXECUTE FUNCTION update_updated_at();

-- ============================================================
-- 4. Project Members (اعضای پروژه)
-- Many-to-many: Users <-> Projects with role
-- ============================================================
CREATE TABLE project_members (
    id              UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    project_id      UUID NOT NULL REFERENCES projects(id) ON DELETE CASCADE,
    user_id         UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    role            project_role NOT NULL DEFAULT 'execution_engineer',
    assigned_at     TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    is_active       BOOLEAN NOT NULL DEFAULT TRUE,
    created_at      TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at      TIMESTAMPTZ NOT NULL DEFAULT NOW()

    -- Constraints
    CONSTRAINT uq_project_members UNIQUE (project_id, user_id)
);

-- Indexes
CREATE INDEX idx_pm_project ON project_members (project_id);
CREATE INDEX idx_pm_user ON project_members (user_id);
CREATE INDEX idx_pm_active ON project_members (project_id, is_active) WHERE is_active = TRUE;

CREATE TRIGGER trg_project_members_updated
    BEFORE UPDATE ON project_members
    FOR EACH ROW EXECUTE FUNCTION update_updated_at();

-- ============================================================
-- 5. Tasks (وظایف) - MAIN TABLE
-- ============================================================
CREATE TABLE tasks (
    id                  UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    title               VARCHAR(300) NOT NULL,
    description         TEXT,
    status              task_status NOT NULL DEFAULT 'todo',
    priority            task_priority NOT NULL DEFAULT 'medium',
    -- Relationships
    project_id          UUID NOT NULL REFERENCES projects(id) ON DELETE CASCADE,
    parent_task_id      UUID REFERENCES tasks(id) ON DELETE CASCADE,  -- for subtask hierarchy
    -- Dates (Jalali format YYYY/MM/DD as strings)
    start_date          VARCHAR(10) NOT NULL,            -- تاریخ شروع (شمسی)
    due_date            VARCHAR(10) NOT NULL,             -- تاریخ سررسید (شمسی)
    completed_at        TIMESTAMPTZ,                      -- تاریخ تکمیل واقعی
    -- Progress & Time
    progress            INTEGER NOT NULL DEFAULT 0 CHECK (progress BETWEEN 0 AND 100),
    estimated_hours     NUMERIC(8,2) NOT NULL DEFAULT 0,
    spent_hours         NUMERIC(8,2) NOT NULL DEFAULT 0,
    -- Tags
    tags                JSONB NOT NULL DEFAULT '[]',
    -- Workflow
    workflow_current    VARCHAR(100),                     -- نام مرحله فعلی گردش کار
    -- Metadata
    created_by          UUID NOT NULL REFERENCES users(id),
    updated_by          UUID REFERENCES users(id),
    created_at          TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at          TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    deleted_at          TIMESTAMPTZ,                       -- soft delete
    -- Versioning for optimistic concurrency
    version             INTEGER NOT NULL DEFAULT 1

    -- Constraints
    -- Note: due_date > start_date is validated at app level (Jalali string comparison)
);

-- Indexes
CREATE INDEX idx_tasks_project ON tasks (project_id) WHERE deleted_at IS NULL;
CREATE INDEX idx_tasks_status ON tasks (status) WHERE deleted_at IS NULL;
CREATE INDEX idx_tasks_priority ON tasks (priority) WHERE deleted_at IS NULL;
CREATE INDEX idx_tasks_parent ON tasks (parent_task_id) WHERE parent_task_id IS NOT NULL AND deleted_at IS NULL;
CREATE INDEX idx_tasks_created_by ON tasks (created_by) WHERE deleted_at IS NULL;
CREATE INDEX idx_tasks_due_date ON tasks (due_date) WHERE deleted_at IS NULL AND status NOT IN ('done', 'cancelled');
CREATE INDEX idx_tasks_title_trgm ON tasks USING gin (title gin_trgm_ops) WHERE deleted_at IS NULL;
CREATE INDEX idx_tasks_tags ON tasks USING gin (tags) WHERE deleted_at IS NULL;
CREATE INDEX idx_tasks_project_status ON tasks (project_id, status) WHERE deleted_at IS NULL;
CREATE INDEX idx_tasks_project_priority ON tasks (project_id, priority) WHERE deleted_at IS NULL;

-- Trigger: updated_at + version increment
CREATE OR REPLACE FUNCTION update_task_timestamp()
RETURNS TRIGGER AS $$
BEGIN
    NEW.updated_at = NOW();
    NEW.version = OLD.version + 1;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER trg_tasks_updated
    BEFORE UPDATE ON tasks
    FOR EACH ROW EXECUTE FUNCTION update_task_timestamp();

-- ============================================================
-- 6. Task Members (اعضای وظیفه)
-- Many-to-many: Users <-> Tasks with role & participation
-- ============================================================
CREATE TABLE task_members (
    id                      UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    task_id                 UUID NOT NULL REFERENCES tasks(id) ON DELETE CASCADE,
    user_id                 UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    role                    task_member_role NOT NULL DEFAULT 'contributor',
    participation_percent   INTEGER NOT NULL DEFAULT 0 CHECK (participation_percent BETWEEN 0 AND 100),
    time_spent_hours        NUMERIC(8,2) NOT NULL DEFAULT 0,
    assigned_at             TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    unassigned_at           TIMESTAMPTZ,                   -- when removed from task
    is_active               BOOLEAN NOT NULL DEFAULT TRUE,
    created_at              TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at              TIMESTAMPTZ NOT NULL DEFAULT NOW()

    -- Constraints
    CONSTRAINT uq_task_members_active UNIQUE (task_id, user_id) WHERE is_active = TRUE
);

-- Indexes
CREATE INDEX idx_tm_task ON task_members (task_id) WHERE is_active = TRUE;
CREATE INDEX idx_tm_user ON task_members (user_id) WHERE is_active = TRUE;
CREATE INDEX idx_tm_task_role ON task_members (task_id, role) WHERE is_active = TRUE;
CREATE INDEX idx_tm_user_role ON task_members (user_id, role) WHERE is_active = TRUE;

CREATE TRIGGER trg_task_members_updated
    BEFORE UPDATE ON task_members
    FOR EACH ROW EXECUTE FUNCTION update_updated_at();

-- ============================================================
-- 7. Subtasks (زیروظایف)
-- ============================================================
CREATE TABLE subtasks (
    id              UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    task_id         UUID NOT NULL REFERENCES tasks(id) ON DELETE CASCADE,
    title           VARCHAR(200) NOT NULL,
    is_done         BOOLEAN NOT NULL DEFAULT FALSE,
    display_order   INTEGER NOT NULL DEFAULT 0,
    completed_at    TIMESTAMPTZ,
    completed_by    UUID REFERENCES users(id),
    created_by      UUID NOT NULL REFERENCES users(id),
    created_at      TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at      TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    deleted_at      TIMESTAMPTZ

    -- Constraints
    CONSTRAINT chk_subtasks_done_completed CHECK (
        (is_done = FALSE AND completed_at IS NULL) OR
        (is_done = TRUE AND completed_at IS NOT NULL)
    )
);

-- Indexes
CREATE INDEX idx_subtasks_task ON subtasks (task_id, display_order) WHERE deleted_at IS NULL;

CREATE TRIGGER trg_subtasks_updated
    BEFORE UPDATE ON subtasks
    FOR EACH ROW EXECUTE FUNCTION update_updated_at();

-- Auto-set completed_at when is_done changes
CREATE OR REPLACE FUNCTION subtask_completion_trigger()
RETURNS TRIGGER AS $$
BEGIN
    IF NEW.is_done = TRUE AND OLD.is_done = FALSE THEN
        NEW.completed_at = NOW();
    ELSIF NEW.is_done = FALSE AND OLD.is_done = TRUE THEN
        NEW.completed_at = NULL;
        NEW.completed_by = NULL;
    END IF;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER trg_subtasks_completion
    BEFORE UPDATE ON subtasks
    FOR EACH ROW EXECUTE FUNCTION subtask_completion_trigger();

-- ============================================================
-- 8. Task Workflow Steps (مراحل گردش کار وظیفه)
-- ============================================================
CREATE TABLE task_workflow_steps (
    id              UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    task_id         UUID NOT NULL REFERENCES tasks(id) ON DELETE CASCADE,
    step_name       VARCHAR(100) NOT NULL,               -- نام مرحله
    step_order      INTEGER NOT NULL,                     -- ترتیب
    status          wf_step_status NOT NULL DEFAULT 'pending',
    assigned_to     UUID REFERENCES users(id),            -- مسئول مرحله
    started_at      TIMESTAMPTZ,
    completed_at    TIMESTAMPTZ,
    completed_by    UUID REFERENCES users(id),
    comment         TEXT,                                  -- نظر مسئول
    created_at      TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at      TIMESTAMPTZ NOT NULL DEFAULT NOW()

    -- Constraints
    CONSTRAINT uq_workflow_task_step UNIQUE (task_id, step_name),
    CONSTRAINT chk_workflow_status_dates CHECK (
        (status = 'pending' AND started_at IS NULL AND completed_at IS NULL) OR
        (status = 'current' AND started_at IS NOT NULL AND completed_at IS NULL) OR
        (status = 'done' AND started_at IS NOT NULL AND completed_at IS NOT NULL)
    )
);

-- Indexes
CREATE INDEX idx_wfs_task ON task_workflow_steps (task_id, step_order);
CREATE INDEX idx_wfs_status ON task_workflow_steps (status);
CREATE INDEX idx_wfs_assigned ON task_workflow_steps (assigned_to) WHERE assigned_to IS NOT NULL;

CREATE TRIGGER trg_workflow_steps_updated
    BEFORE UPDATE ON task_workflow_steps
    FOR EACH ROW EXECUTE FUNCTION update_updated_at();

-- ============================================================
-- 9. Task Comments (نظرات و بحث وظیفه)
-- ============================================================
CREATE TABLE task_comments (
    id              UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    task_id         UUID NOT NULL REFERENCES tasks(id) ON DELETE CASCADE,
    user_id         UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    type            task_comment_type NOT NULL DEFAULT 'comment',
    body            TEXT NOT NULL,
    -- For threaded replies
    parent_comment_id UUID REFERENCES task_comments(id) ON DELETE CASCADE,
    -- Metadata
    is_edited       BOOLEAN NOT NULL DEFAULT FALSE,
    edited_at       TIMESTAMPTZ,
    -- Soft delete for user deletion (keep for audit)
    is_deleted      BOOLEAN NOT NULL DEFAULT FALSE,
    deleted_at      TIMESTAMPTZ,
    -- Mentions (extracted from body for notification)
    mentions        JSONB NOT NULL DEFAULT '[]',           -- array of user_id
    created_at      TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at      TIMESTAMPTZ NOT NULL DEFAULT NOW()

    -- Constraints
    CONSTRAINT chk_comment_body_not_empty CHECK (LENGTH(TRIM(body)) > 0)
);

-- Indexes
CREATE INDEX idx_comments_task ON task_comments (task_id, created_at) WHERE is_deleted = FALSE;
CREATE INDEX idx_comments_user ON task_comments (user_id);
CREATE INDEX idx_comments_parent ON task_comments (parent_comment_id) WHERE parent_comment_id IS NOT NULL;
CREATE INDEX idx_comments_mentions ON task_comments USING gin (mentions) WHERE mentions != '[]';

CREATE TRIGGER trg_comments_updated
    BEFORE UPDATE ON task_comments
    FOR EACH ROW EXECUTE FUNCTION update_updated_at();

-- ============================================================
-- 10. Task Time Logs (ثبت زمان)
-- Tracks time spent by each user on each task
-- ============================================================
CREATE TABLE task_time_logs (
    id              UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    task_id         UUID NOT NULL REFERENCES tasks(id) ON DELETE CASCADE,
    user_id         UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    hours           NUMERIC(6,2) NOT NULL CHECK (hours > 0 AND hours <= 24),
    description     VARCHAR(500),                         -- شرح کار انجام‌شده
    log_date        DATE NOT NULL DEFAULT CURRENT_DATE,   -- تاریخ ثبت
    source          time_log_source NOT NULL DEFAULT 'manual',
    -- For timer sessions
    timer_started_at TIMESTAMPTZ,                          -- شروع تایمر
    timer_stopped_at TIMESTAMPTZ,                          -- توقف تایمر
    -- Metadata
    created_at      TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at      TIMESTAMPTZ NOT NULL DEFAULT NOW()

    -- Constraints
    CONSTRAINT chk_timer_consistency CHECK (
        (source = 'timer' AND timer_started_at IS NOT NULL AND timer_stopped_at IS NOT NULL AND timer_stopped_at > timer_started_at) OR
        (source != 'timer' AND timer_started_at IS NULL AND timer_stopped_at IS NULL)
    )
);

-- Indexes
CREATE INDEX idx_time_logs_task ON task_time_logs (task_id, log_date);
CREATE INDEX idx_time_logs_user ON task_time_logs (user_id, log_date);
CREATE INDEX idx_time_logs_date ON task_time_logs (log_date);

CREATE TRIGGER trg_time_logs_updated
    BEFORE UPDATE ON task_time_logs
    FOR EACH ROW EXECUTE FUNCTION update_updated_at();

-- ============================================================
-- 11. Task Attachments (پیوست‌های وظیفه)
-- Links tasks to documents in the documents module
-- ============================================================
CREATE TABLE task_attachments (
    id              UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    task_id         UUID NOT NULL REFERENCES tasks(id) ON DELETE CASCADE,
    document_id     UUID NOT NULL,                         -- FK to documents table (future)
    file_name       VARCHAR(255) NOT NULL,
    file_size       BIGINT NOT NULL,
    mime_type       VARCHAR(100) NOT NULL,
    -- MinIO storage info
    storage_path    VARCHAR(500) NOT NULL,
    -- Metadata
    uploaded_by     UUID NOT NULL REFERENCES users(id),
    created_at      TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    deleted_at      TIMESTAMPTZ

    -- No FK to documents yet (documents module schema to be added later)
);

-- Indexes
CREATE INDEX idx_attachments_task ON task_attachments (task_id) WHERE deleted_at IS NULL;
CREATE INDEX idx_attachments_uploader ON task_attachments (uploaded_by);

-- ============================================================
-- 12. Task Activity Log (لاگ فعالیت / Audit Trail)
-- Complete audit trail for all task operations
-- ============================================================
CREATE TABLE task_activity_log (
    id              UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    task_id         UUID NOT NULL REFERENCES tasks(id) ON DELETE CASCADE,
    activity_type   task_activity_type NOT NULL,
    -- Actor
    actor_id        UUID NOT NULL REFERENCES users(id),
    actor_name      VARCHAR(100) NOT NULL,                -- snapshot for history
    actor_role      VARCHAR(50),                           -- role at time of action
    -- Change details
    field_name      VARCHAR(100),                          -- which field changed
    old_value       TEXT,                                  -- previous value
    new_value       TEXT,                                  -- new value
    -- Context
    description     TEXT,                                  -- human-readable description
    ip_address      INET,                                  -- request IP
    user_agent      TEXT,                                  -- browser/device
    -- Metadata
    metadata        JSONB NOT NULL DEFAULT '{}',           -- additional structured data
    created_at      TIMESTAMPTZ NOT NULL DEFAULT NOW()

    -- This table is append-only (no updates, no deletes)
    -- No updated_at column needed
);

-- Indexes
CREATE INDEX idx_activity_task ON task_activity_log (task_id, created_at DESC);
CREATE INDEX idx_activity_actor ON task_activity_log (actor_id, created_at DESC);
CREATE INDEX idx_activity_type ON task_activity_log (activity_type, created_at DESC);
CREATE INDEX idx_activity_created ON task_activity_log (created_at DESC);

-- ============================================================
-- 13. Task Labels (برچسب‌های وظیفه)
-- Separate table for managing labels/tags per project
-- ============================================================
CREATE TABLE task_labels (
    id              UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    project_id      UUID NOT NULL REFERENCES projects(id) ON DELETE CASCADE,
    name            VARCHAR(50) NOT NULL,
    color           VARCHAR(7) NOT NULL DEFAULT '#10b981', -- hex color
    description     VARCHAR(200),
    display_order   INTEGER NOT NULL DEFAULT 0,
    created_at      TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at      TIMESTAMPTZ NOT NULL DEFAULT NOW()

    -- Constraints
    CONSTRAINT uq_labels_project_name UNIQUE (project_id, name)
);

-- Indexes
CREATE INDEX idx_labels_project ON task_labels (project_id, display_order);

CREATE TRIGGER trg_labels_updated
    BEFORE UPDATE ON task_labels
    FOR EACH ROW EXECUTE FUNCTION update_updated_at();

-- ============================================================
-- 14. Task-Label Association (ارتباط وظیفه و برچسب)
-- ============================================================
CREATE TABLE task_label_associations (
    task_id         UUID NOT NULL REFERENCES tasks(id) ON DELETE CASCADE,
    label_id        UUID NOT NULL REFERENCES task_labels(id) ON DELETE CASCADE,
    assigned_at     TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    assigned_by     UUID REFERENCES users(id),

    PRIMARY KEY (task_id, label_id)
);

-- No additional indexes needed (composite PK covers lookups)

-- ============================================================
-- 15. Task Watchers (دنبال‌کنندگان وظیفه)
-- Users who want to be notified about a task without being members
-- ============================================================
CREATE TABLE task_watchers (
    task_id         UUID NOT NULL REFERENCES tasks(id) ON DELETE CASCADE,
    user_id         UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    watched_at      TIMESTAMPTZ NOT NULL DEFAULT NOW(),

    PRIMARY KEY (task_id, user_id)
);

-- ============================================================
-- VIEWS (نماهای مفید)
-- ============================================================

-- View: Task Summary (خلاصه وظیفه با اطلاعات مرتبط)
CREATE OR REPLACE VIEW v_task_summary AS
SELECT
    t.id,
    t.title,
    t.status,
    t.priority,
    t.project_id,
    p.name AS project_name,
    t.progress,
    t.due_date,
    t.spent_hours,
    t.estimated_hours,
    -- Count members
    (SELECT COUNT(*) FROM task_members tm WHERE tm.task_id = t.id AND tm.is_active = TRUE) AS member_count,
    -- Count subtasks
    (SELECT COUNT(*) FROM subtasks s WHERE s.task_id = t.id AND s.deleted_at IS NULL) AS subtask_count,
    (SELECT COUNT(*) FROM subtasks s WHERE s.task_id = t.id AND s.is_done = TRUE AND s.deleted_at IS NULL) AS subtask_done_count,
    -- Count comments
    (SELECT COUNT(*) FROM task_comments c WHERE c.task_id = t.id AND c.is_deleted = FALSE) AS comment_count,
    -- Count attachments
    (SELECT COUNT(*) FROM task_attachments a WHERE a.task_id = t.id AND a.deleted_at IS NULL) AS attachment_count,
    -- Is overdue
    CASE WHEN t.due_date < to_char(NOW(), 'YYYY/MM/DD')::VARCHAR AND t.status NOT IN ('done') THEN TRUE ELSE FALSE END AS is_overdue
FROM tasks t
JOIN projects p ON t.project_id = p.id
WHERE t.deleted_at IS NULL;

-- View: User Task Workload (بار کاری کاربر)
CREATE OR REPLACE VIEW v_user_task_workload AS
SELECT
    tm.user_id,
    u.name AS user_name,
    u.organization_id,
    t.project_id,
    p.name AS project_name,
    COUNT(*) AS active_task_count,
    SUM(CASE WHEN t.priority = 'critical' THEN 1 ELSE 0 END) AS critical_count,
    SUM(CASE WHEN t.priority = 'high' THEN 1 ELSE 0 END) AS high_count,
    SUM(t.estimated_hours - t.spent_hours) AS remaining_hours,
    SUM(CASE WHEN t.due_date < to_char(NOW(), 'YYYY/MM/DD')::VARCHAR AND t.status NOT IN ('done') THEN 1 ELSE 0 END) AS overdue_count
FROM task_members tm
JOIN users u ON tm.user_id = u.id
JOIN tasks t ON tm.task_id = t.id
JOIN projects p ON t.project_id = p.id
WHERE tm.is_active = TRUE
  AND t.deleted_at IS NULL
  AND t.status NOT IN ('done')
GROUP BY tm.user_id, u.name, u.organization_id, t.project_id, p.name;

-- ============================================================
-- FUNCTIONS & TRIGGERS (توابع و محرک‌ها)
-- ============================================================

-- Function: Update task spent_hours when time log is inserted
CREATE OR REPLACE FUNCTION update_task_spent_hours()
RETURNS TRIGGER AS $$
BEGIN
    UPDATE tasks
    SET spent_hours = (
        SELECT COALESCE(SUM(hours), 0)
        FROM task_time_logs
        WHERE task_id = NEW.task_id
    )
    WHERE id = NEW.task_id;

    -- Also update task_members time_spent_hours
    UPDATE task_members
    SET time_spent_hours = (
        SELECT COALESCE(SUM(hours), 0)
        FROM task_time_logs
        WHERE task_id = NEW.task_id AND user_id = NEW.user_id
    )
    WHERE task_id = NEW.task_id AND user_id = NEW.user_id;

    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER trg_time_log_update_hours
    AFTER INSERT OR UPDATE OR DELETE ON task_time_logs
    FOR EACH ROW EXECUTE FUNCTION update_task_spent_hours();

-- Function: Auto-calculate task progress from subtasks
CREATE OR REPLACE FUNCTION recalculate_task_progress()
RETURNS TRIGGER AS $$
DECLARE
    total_subtasks INTEGER;
    done_subtasks INTEGER;
BEGIN
    SELECT COUNT(*), COUNT(*) FILTER (WHERE is_done = TRUE)
    INTO total_subtasks, done_subtasks
    FROM subtasks
    WHERE task_id = NEW.task_id AND deleted_at IS NULL;

    IF total_subtasks > 0 THEN
        UPDATE tasks
        SET progress = ROUND((done_subtasks::FLOAT / total_subtasks) * 100)
        WHERE id = NEW.task_id;
    END IF;

    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER trg_subtask_progress_update
    AFTER INSERT OR UPDATE OF is_done OR DELETE ON subtasks
    FOR EACH ROW EXECUTE FUNCTION recalculate_task_progress();

-- Function: Log task activity on status change
CREATE OR REPLACE FUNCTION log_task_status_change()
RETURNS TRIGGER AS $$
BEGIN
    IF OLD.status IS DISTINCT FROM NEW.status THEN
        INSERT INTO task_activity_log (task_id, activity_type, actor_id, actor_name, field_name, old_value, new_value, description)
        VALUES (
            NEW.id,
            'status_changed',
            COALESCE(NEW.updated_by, NEW.created_by),
            (SELECT name FROM users WHERE id = COALESCE(NEW.updated_by, NEW.created_by)),
            'status',
            OLD.status::TEXT,
            NEW.status::TEXT,
            'وضعیت از ' || OLD.status::TEXT || ' به ' || NEW.status::TEXT || ' تغییر کرد'
        );

        -- If task is completed, set completed_at
        IF NEW.status = 'done' AND OLD.status != 'done' THEN
            NEW.completed_at = NOW();
            INSERT INTO task_activity_log (task_id, activity_type, actor_id, actor_name, description)
            VALUES (NEW.id, 'completed', COALESCE(NEW.updated_by, NEW.created_by),
                    (SELECT name FROM users WHERE id = COALESCE(NEW.updated_by, NEW.created_by)),
                    'وظیفه تکمیل شد');
        ELSIF NEW.status != 'done' AND OLD.status = 'done' THEN
            NEW.completed_at = NULL;
            INSERT INTO task_activity_log (task_id, activity_type, actor_id, actor_name, description)
            VALUES (NEW.id, 'reopened', COALESCE(NEW.updated_by, NEW.created_by),
                    (SELECT name FROM users WHERE id = COALESCE(NEW.updated_by, NEW.created_by)),
                    'وظیفه بازگشایی شد');
        END IF;
    END IF;

    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER trg_task_status_change
    BEFORE UPDATE OF status ON tasks
    FOR EACH ROW EXECUTE FUNCTION log_task_status_change();

-- Function: Update project cached task counts
CREATE OR REPLACE FUNCTION update_project_task_counts()
RETURNS TRIGGER AS $$
BEGIN
    UPDATE projects SET
        open_tasks = (
            SELECT COUNT(*) FROM tasks
            WHERE project_id = COALESCE(NEW.project_id, OLD.project_id)
            AND status NOT IN ('done')
            AND deleted_at IS NULL
        ),
        overdue_tasks = (
            SELECT COUNT(*) FROM tasks
            WHERE project_id = COALESCE(NEW.project_id, OLD.project_id)
            AND due_date < to_char(NOW(), 'YYYY/MM/DD')::VARCHAR
            AND status NOT IN ('done')
            AND deleted_at IS NULL
        )
    WHERE id = COALESCE(NEW.project_id, OLD.project_id);

    RETURN COALESCE(NEW, OLD);
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER trg_update_project_counts_insert
    AFTER INSERT ON tasks
    FOR EACH ROW EXECUTE FUNCTION update_project_task_counts();

CREATE TRIGGER trg_update_project_counts_update
    AFTER UPDATE OF status, due_date, deleted_at ON tasks
    FOR EACH ROW EXECUTE FUNCTION update_project_task_counts();

CREATE TRIGGER trg_update_project_counts_delete
    AFTER DELETE ON tasks
    FOR EACH ROW EXECUTE FUNCTION update_project_task_counts();

-- ============================================================
-- COMMENTS (توضیحات)
-- ============================================================
-- This schema covers the Task Management module completely.
-- Future modules (Documents, Correspondence, Contracts, Procurement)
-- will be added in separate schema files.
--
-- Naming Convention:
--   - Tables: snake_case, plural (tasks, task_members)
--   - Columns: snake_case
--   - Foreign keys: {table_singular}_id (task_id, user_id)
--   - Indexes: idx_{table}_{columns}
--   - Constraints: chk_{table}_{description}, uq_{table}_{description}
--   - Triggers: trg_{table}_{action}
--   - Functions: {action}_{target}()
--   - Views: v_{name}
--
-- All tables use:
--   - UUID primary keys (uuid_generate_v4)
--   - TIMESTAMPTZ for all timestamps (with timezone)
--   - Soft delete (deleted_at) where appropriate
--   - updated_at auto-trigger
--   - created_at NOT NULL DEFAULT NOW()
--
-- Audit Trail:
--   - task_activity_log is append-only (no UPDATE or DELETE)
--   - Records all status changes, assignments, time logs, etc.
--   - Includes actor snapshot (name) for historical accuracy
-- ============================================================
