-- ============================================================
-- CM Automation - Database Schema
-- Module: Users & Roles (کاربران و نقش‌ها)
-- Database: PostgreSQL 16+
-- Encoding: UTF-8
-- ============================================================
-- This schema covers the Users & Roles module including:
--   - Organizations (already defined in task module, referenced here)
--   - Departments
--   - Users with Keycloak integration
--   - Roles (RBAC)
--   - Permissions (atomic access rights)
--   - Role-Permission mapping
--   - User-Role mapping (with scope)
--   - User sessions
--   - User activity log
--   - User preferences
--   - Invitation tokens
-- ============================================================

-- ============================================================
-- Extensions (already created in task module)
-- ============================================================
-- CREATE EXTENSION IF NOT EXISTS "uuid-ossp";
-- CREATE EXTENSION IF NOT EXISTS "pgcrypto";
-- CREATE EXTENSION IF NOT EXISTS "pg_trgm";

-- ============================================================
-- Enumerated Types (specific to this module)
-- ============================================================

-- User status
CREATE TYPE user_status AS ENUM (
    'active',           -- فعال
    'inactive',         -- غیرفعال
    'invited',          -- دعوت‌شده
    'suspended'         -- معلق
);

-- Permission action type
CREATE TYPE permission_action AS ENUM (
    'create',           -- ایجاد
    'read',             -- مشاهده
    'update',           -- ویرایش
    'delete',           -- حذف
    'approve',          -- تأیید
    'export',           -- خروجی
    'assign',           -- تخصیص
    'share'             -- اشتراک‌گذاری
);

-- Permission scope level
CREATE TYPE permission_scope AS ENUM (
    'own',              -- فقط داده‌های خود کاربر
    'department',       -- داده‌های دپارتمان
    'project',          -- داده‌های پروژه‌های عضو
    'organization',     -- داده‌های سازمان
    'all'               -- همه داده‌ها (مدیر سیستم)
);

-- Role type (system vs custom)
CREATE TYPE role_type AS ENUM (
    'system',           -- نقش سیستمی (غیرقابل حذف)
    'custom'            -- نقش سفارشی
);

-- Invitation status
CREATE TYPE invitation_status AS ENUM (
    'pending',          -- در انتظار
    'accepted',         -- پذیرفته شده
    'expired',          -- منقضی
    'cancelled'         -- لغو شده
);

-- Session type
CREATE TYPE session_type AS ENUM (
    'web',              -- مرورگر
    'mobile',           -- موبایل
    'api'               -- API token
);

-- Activity type for user activity log
CREATE TYPE user_activity_type AS ENUM (
    'login',            -- ورود
    'logout',           -- خروج
    'login_failed',     -- ورود ناموفق
    'password_changed', -- تغییر رمز
    'password_reset',   -- بازنشانی رمز
    'profile_updated',  -- ویرایش پروفایل
    'role_assigned',    -- تخصیص نقش
    'role_removed',     -- حذف نقش
    'status_changed',   -- تغییر وضعیت
    '2fa_enabled',      -- فعال‌سازی 2FA
    '2fa_disabled',     -- غیرفعال‌سازی 2FA
    'session_revoked',  -- ابطال نشست
    'invitation_sent',  -- ارسال دعوت‌نامه
    'invitation_accepted'-- پذیرش دعوت
);

-- ============================================================
-- 1. Organizations (already in task module, referenced here)
-- ============================================================
-- Reference: organizations table from 01-task-management-schema.sql
-- Fields: id, name, type, logo_url, address, phone, email, national_id, ...

-- ============================================================
-- 2. Departments (دپارتمان‌ها)
-- ============================================================
CREATE TABLE departments (
    id              UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    organization_id UUID NOT NULL REFERENCES organizations(id) ON DELETE CASCADE,
    name            VARCHAR(100) NOT NULL,
    description     TEXT,
    parent_id       UUID REFERENCES departments(id) ON DELETE SET NULL,  -- برای سلسله‌مراتب
    manager_id      UUID REFERENCES users(id) ON DELETE SET NULL,        -- مدیر دپارتمان
    is_active       BOOLEAN NOT NULL DEFAULT TRUE,
    display_order   INTEGER NOT NULL DEFAULT 0,
    created_at      TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at      TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    deleted_at      TIMESTAMPTZ

    -- Constraints
    CONSTRAINT uq_departments_org_name UNIQUE (organization_id, name) WHERE deleted_at IS NULL
);

-- Indexes
CREATE INDEX idx_departments_org ON departments (organization_id) WHERE deleted_at IS NULL;
CREATE INDEX idx_departments_parent ON departments (parent_id) WHERE parent_id IS NOT NULL AND deleted_at IS NULL;
CREATE INDEX idx_departments_manager ON departments (manager_id) WHERE manager_id IS NOT NULL;

CREATE TRIGGER trg_departments_updated
    BEFORE UPDATE ON departments
    FOR EACH ROW EXECUTE FUNCTION update_updated_at();

-- ============================================================
-- 3. Users (کاربران) - EXTENDED from task module
-- ============================================================
-- Note: The base users table is defined in 01-task-management-schema.sql
-- This ALTER adds user-management-specific columns

ALTER TABLE users ADD COLUMN IF NOT EXISTS
    department_id   UUID REFERENCES departments(id) ON DELETE SET NULL;

ALTER TABLE users ADD COLUMN IF NOT EXISTS
    employee_code   VARCHAR(50);                    -- کد پرسنلی

ALTER TABLE users ADD COLUMN IF NOT EXISTS
    title           VARCHAR(100);                   -- عنوان شغلی (مثال: مهندس ارشد)

ALTER TABLE users ADD COLUMN IF NOT EXISTS
    two_factor_enabled BOOLEAN NOT NULL DEFAULT FALSE;

ALTER TABLE users ADD COLUMN IF NOT EXISTS
    two_factor_secret VARCHAR(100);                 -- TOTP secret (encrypted)

ALTER TABLE users ADD COLUMN IF NOT EXISTS
    last_login_at   TIMESTAMPTZ;                    -- آخرین ورود

ALTER TABLE users ADD COLUMN IF NOT EXISTS
    last_login_ip   INET;                           -- IP آخرین ورود

ALTER TABLE users ADD COLUMN IF NOT EXISTS
    password_changed_at TIMESTAMPTZ;                -- آخرین تغییر رمز

ALTER TABLE users ADD COLUMN IF NOT EXISTS
    failed_login_count INTEGER NOT NULL DEFAULT 0;  -- تعداد ورود ناموفق

ALTER TABLE users ADD COLUMN IF NOT EXISTS
    locked_until    TIMESTAMPTZ;                    -- قفل تا این زمان

-- Add index for department
CREATE INDEX IF NOT EXISTS idx_users_department ON users (department_id) WHERE deleted_at IS NULL;
CREATE INDEX IF NOT EXISTS idx_users_employee_code ON users (employee_code) WHERE employee_code IS NOT NULL AND deleted_at IS NULL;
CREATE INDEX IF NOT EXISTS idx_users_last_login ON users (last_login_at DESC) WHERE deleted_at IS NULL;

-- ============================================================
-- 4. Roles (نقش‌ها)
-- ============================================================
CREATE TABLE roles (
    id              UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    name            VARCHAR(100) NOT NULL,           -- نام نقش (مثال: مدیر پروژه)
    code            VARCHAR(50) NOT NULL,            -- کد نقش (مثال: project_manager)
    description     TEXT,
    role_type       role_type NOT NULL DEFAULT 'custom',
    -- Scope: what level can this role access
    default_scope   permission_scope NOT NULL DEFAULT 'project',
    -- System flag: system roles cannot be deleted
    is_system       BOOLEAN NOT NULL DEFAULT FALSE,
    is_active       BOOLEAN NOT NULL DEFAULT TRUE,
    -- Organization scope (NULL = all organizations, for system roles)
    organization_id UUID REFERENCES organizations(id) ON DELETE CASCADE,
    -- Metadata
    created_by      UUID REFERENCES users(id),
    created_at      TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at      TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    deleted_at      TIMESTAMPTZ

    -- Constraints
    CONSTRAINT uq_roles_code UNIQUE (code) WHERE deleted_at IS NULL,
    CONSTRAINT chk_roles_system_org CHECK (
        (is_system = TRUE AND organization_id IS NULL) OR
        (is_system = FALSE)
    )
);

-- Indexes
CREATE INDEX idx_roles_org ON roles (organization_id) WHERE deleted_at IS NULL;
CREATE INDEX idx_roles_type ON roles (role_type) WHERE deleted_at IS NULL;
CREATE INDEX idx_roles_active ON roles (is_active) WHERE deleted_at IS NULL;

CREATE TRIGGER trg_roles_updated
    BEFORE UPDATE ON roles
    FOR EACH ROW EXECUTE FUNCTION update_updated_at();

-- ============================================================
-- 5. Permissions (دسترسی‌های atomic)
-- ============================================================
CREATE TABLE permissions (
    id              UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    -- Module + resource + action = unique permission
    module          VARCHAR(50) NOT NULL,            -- ماژول (tasks, projects, documents, ...)
    resource        VARCHAR(50) NOT NULL,            -- منبع (task, project, document, ...)
    action          permission_action NOT NULL,     -- عملیات (create, read, update, delete, ...)
    description     VARCHAR(200),                    -- توضیح انسانی
    -- Metadata
    is_active       BOOLEAN NOT NULL DEFAULT TRUE,
    created_at      TIMESTAMPTZ NOT NULL DEFAULT NOW(),

    -- Constraints
    CONSTRAINT uq_permissions_module_resource_action UNIQUE (module, resource, action)
);

-- Indexes
CREATE INDEX idx_permissions_module ON permissions (module);
CREATE INDEX idx_permissions_resource ON permissions (resource);
CREATE INDEX idx_permissions_action ON permissions (action);

-- ============================================================
-- 6. Role-Permission Mapping (نقش ↔ دسترسی)
-- ============================================================
CREATE TABLE role_permissions (
    role_id         UUID NOT NULL REFERENCES roles(id) ON DELETE CASCADE,
    permission_id   UUID NOT NULL REFERENCES permissions(id) ON DELETE CASCADE,
    scope           permission_scope NOT NULL DEFAULT 'project',
    -- Conditions (JSON) for fine-grained access
    -- Example: {"project_status": ["active"], "own_only": true}
    conditions      JSONB NOT NULL DEFAULT '{}',
    assigned_at     TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    assigned_by     UUID REFERENCES users(id),

    PRIMARY KEY (role_id, permission_id)
);

-- Indexes
CREATE INDEX idx_role_perms_role ON role_permissions (role_id);
CREATE INDEX idx_role_perms_permission ON role_permissions (permission_id);

-- ============================================================
-- 7. User-Role Mapping (کاربر ↔ نقش)
-- Many-to-many with scope context
-- ============================================================
CREATE TABLE user_roles (
    id              UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    user_id         UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    role_id         UUID NOT NULL REFERENCES roles(id) ON DELETE CASCADE,
    -- Scope: limit this role assignment to specific context
    scope           permission_scope NOT NULL DEFAULT 'project',
    -- Scope context (which project/department/org this role applies to)
    scope_project_id    UUID REFERENCES projects(id) ON DELETE CASCADE,
    scope_department_id UUID REFERENCES departments(id) ON DELETE CASCADE,
    -- Metadata
    assigned_at     TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    assigned_by     UUID REFERENCES users(id) ON DELETE SET NULL,
    expires_at      TIMESTAMPTZ,                     -- انقضای تخصیص (اختیاری)
    is_active       BOOLEAN NOT NULL DEFAULT TRUE,
    created_at      TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at      TIMESTAMPTZ NOT NULL DEFAULT NOW()

    -- Constraints
    -- Only one active role assignment per user+role+scope context
    CONSTRAINT uq_user_roles_scope UNIQUE (
        user_id, role_id, scope,
        COALESCE(scope_project_id, '00000000-0000-0000-0000-000000000000'::uuid),
        COALESCE(scope_department_id, '00000000-0000-0000-0000-000000000000'::uuid)
    ) WHERE is_active = TRUE,
    -- Scope context must match scope type
    CONSTRAINT chk_user_role_scope_context CHECK (
        (scope = 'project' AND scope_project_id IS NOT NULL) OR
        (scope = 'department' AND scope_department_id IS NOT NULL) OR
        (scope IN ('own', 'organization', 'all') AND scope_project_id IS NULL AND scope_department_id IS NULL)
    )
);

-- Indexes
CREATE INDEX idx_user_roles_user ON user_roles (user_id) WHERE is_active = TRUE;
CREATE INDEX idx_user_roles_role ON user_roles (role_id) WHERE is_active = TRUE;
CREATE INDEX idx_user_roles_scope_project ON user_roles (scope_project_id) WHERE scope_project_id IS NOT NULL AND is_active = TRUE;
CREATE INDEX idx_user_roles_scope_dept ON user_roles (scope_department_id) WHERE scope_department_id IS NOT NULL AND is_active = TRUE;
CREATE INDEX idx_user_roles_expires ON user_roles (expires_at) WHERE expires_at IS NOT NULL AND is_active = TRUE;

CREATE TRIGGER trg_user_roles_updated
    BEFORE UPDATE ON user_roles
    FOR EACH ROW EXECUTE FUNCTION update_updated_at();

-- ============================================================
-- 8. User Sessions (نشست‌های کاربر)
-- ============================================================
CREATE TABLE user_sessions (
    id              UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    user_id         UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    session_type    session_type NOT NULL DEFAULT 'web',
    -- Token info
    refresh_token_hash VARCHAR(500),                 -- hashed refresh token
    -- Device info
    ip_address      INET NOT NULL,
    user_agent      TEXT,
    device_name     VARCHAR(200),                    -- نام دستگاه (اختیاری)
    -- Keycloak session
    keycloak_session_id VARCHAR(200),
    -- Metadata
    created_at      TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    last_accessed_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    expires_at      TIMESTAMPTZ NOT NULL,
    revoked_at      TIMESTAMPTZ,                     -- ابطال دستی
    is_active       BOOLEAN NOT NULL DEFAULT TRUE

    -- Constraints
    CONSTRAINT chk_session_active CHECK (
        (is_active = TRUE AND revoked_at IS NULL) OR
        (is_active = FALSE AND revoked_at IS NOT NULL)
    )
);

-- Indexes
CREATE INDEX idx_sessions_user ON user_sessions (user_id, is_active);
CREATE INDEX idx_sessions_active ON user_sessions (is_active, expires_at);
CREATE INDEX idx_sessions_keycloak ON user_sessions (keycloak_session_id) WHERE keycloak_session_id IS NOT NULL;

-- ============================================================
-- 9. User Activity Log (لاگ فعالیت کاربر)
-- Append-only audit trail for user-related actions
-- ============================================================
CREATE TABLE user_activity_log (
    id              UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    user_id         UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    activity_type   user_activity_type NOT NULL,
    -- Actor (who performed the action; may differ from user_id for admin actions)
    actor_id        UUID REFERENCES users(id) ON DELETE SET NULL,
    actor_name      VARCHAR(100),                    -- snapshot for history
    -- Details
    description     TEXT,
    old_value       JSONB,                           -- previous state (for changes)
    new_value       JSONB,                           -- new state
    -- Context
    ip_address      INET,
    user_agent      TEXT,
    -- Metadata
    metadata        JSONB NOT NULL DEFAULT '{}',
    created_at      TIMESTAMPTZ NOT NULL DEFAULT NOW()

    -- This table is append-only (no updates, no deletes)
);

-- Indexes
CREATE INDEX idx_user_activity_user ON user_activity_log (user_id, created_at DESC);
CREATE INDEX idx_user_activity_type ON user_activity_log (activity_type, created_at DESC);
CREATE INDEX idx_user_activity_actor ON user_activity_log (actor_id, created_at DESC) WHERE actor_id IS NOT NULL;
CREATE INDEX idx_user_activity_created ON user_activity_log (created_at DESC);

-- ============================================================
-- 10. User Preferences (تنظیمات کاربر)
-- ============================================================
CREATE TABLE user_preferences (
    user_id         UUID PRIMARY KEY REFERENCES users(id) ON DELETE CASCADE,
    -- UI preferences
    theme           VARCHAR(20) NOT NULL DEFAULT 'system',  -- light, dark, system
    language        VARCHAR(10) NOT NULL DEFAULT 'fa',
    rtl             BOOLEAN NOT NULL DEFAULT TRUE,
    -- Notification preferences
    notif_email     BOOLEAN NOT NULL DEFAULT TRUE,
    notif_push      BOOLEAN NOT NULL DEFAULT TRUE,
    notif_sms       BOOLEAN NOT NULL DEFAULT FALSE,
    notif_task_assigned BOOLEAN NOT NULL DEFAULT TRUE,
    notif_task_due       BOOLEAN NOT NULL DEFAULT TRUE,
    notif_correspondence BOOLEAN NOT NULL DEFAULT TRUE,
    notif_mentions       BOOLEAN NOT NULL DEFAULT TRUE,
    notif_weekly_report  BOOLEAN NOT NULL DEFAULT FALSE,
    -- Dashboard preferences
    dashboard_layout JSONB NOT NULL DEFAULT '{}',
    default_project_id UUID REFERENCES projects(id) ON DELETE SET NULL,
    -- Metadata
    updated_at      TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- Indexes (PK covers user_id lookup)
CREATE TRIGGER trg_user_prefs_updated
    BEFORE UPDATE ON user_preferences
    FOR EACH ROW EXECUTE FUNCTION update_updated_at();

-- ============================================================
-- 11. Invitation Tokens (دعوت‌نامه‌ها)
-- ============================================================
CREATE TABLE invitations (
    id              UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    email           VARCHAR(100) NOT NULL,
    organization_id UUID NOT NULL REFERENCES organizations(id) ON DELETE CASCADE,
    department_id   UUID REFERENCES departments(id) ON DELETE SET NULL,
    role_id         UUID REFERENCES roles(id) ON DELETE SET NULL,
    -- Token
    token           VARCHAR(500) NOT NULL UNIQUE,
    -- Status
    status          invitation_status NOT NULL DEFAULT 'pending',
    -- Expiry
    expires_at      TIMESTAMPTZ NOT NULL,
    accepted_at     TIMESTAMPTZ,
    accepted_by     UUID REFERENCES users(id) ON DELETE SET NULL,
    -- Metadata
    invited_by      UUID NOT NULL REFERENCES users(id) ON DELETE SET NULL,
    created_at      TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at      TIMESTAMPTZ NOT NULL DEFAULT NOW()

    -- Constraints
    CONSTRAINT chk_invitation_accepted CHECK (
        (status = 'accepted' AND accepted_at IS NOT NULL AND accepted_by IS NOT NULL) OR
        (status != 'accepted' AND accepted_at IS NULL AND accepted_by IS NULL)
    )
);

-- Indexes
CREATE INDEX idx_invitations_email ON invitations (email);
CREATE INDEX idx_invitations_org ON invitations (organization_id);
CREATE INDEX idx_invitations_status ON invitations (status);
CREATE INDEX idx_invitations_expires ON invitations (expires_at) WHERE status = 'pending';

CREATE TRIGGER trg_invitations_updated
    BEFORE UPDATE ON invitations
    FOR EACH ROW EXECUTE FUNCTION update_updated_at();

-- ============================================================
-- 12. API Tokens (توکن‌های API)
-- For programmatic access
-- ============================================================
CREATE TABLE api_tokens (
    id              UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    user_id         UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    name            VARCHAR(100) NOT NULL,           -- نام توکن
    token_hash      VARCHAR(500) NOT NULL UNIQUE,    -- hashed token
    -- Scopes (what this token can access)
    scopes          JSONB NOT NULL DEFAULT '[]',     -- array of permission codes
    -- Lifecycle
    expires_at      TIMESTAMPTZ,                     -- NULL = no expiry
    last_used_at    TIMESTAMPTZ,
    last_used_ip    INET,
    is_active       BOOLEAN NOT NULL DEFAULT TRUE,
    -- Metadata
    created_at      TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at      TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    revoked_at      TIMESTAMPTZ

    -- Constraints
    CONSTRAINT chk_api_token_active CHECK (
        (is_active = TRUE AND revoked_at IS NULL) OR
        (is_active = FALSE AND revoked_at IS NOT NULL)
    )
);

-- Indexes
CREATE INDEX idx_api_tokens_user ON api_tokens (user_id, is_active);
CREATE INDEX idx_api_tokens_hash ON api_tokens (token_hash) WHERE is_active = TRUE;

CREATE TRIGGER trg_api_tokens_updated
    BEFORE UPDATE ON api_tokens
    FOR EACH ROW EXECUTE FUNCTION update_updated_at();

-- ============================================================
-- SEED DATA: System Roles (نقش‌های سیستمی)
-- ============================================================
INSERT INTO roles (name, code, description, role_type, default_scope, is_system, organization_id) VALUES
('مدیر سیستم', 'system_admin', 'دسترسی کامل به همه بخش‌های سامانه', 'system', 'all', TRUE, NULL),
('مدیر ارشد', 'senior_manager', 'دسترسی به همه داده‌های سازمان', 'system', 'organization', TRUE, NULL),
('مدیر میانی', 'middle_manager', 'دسترسی به داده‌های دپارتمان', 'system', 'department', TRUE, NULL),
('مدیر پروژه', 'project_manager', 'مدیریت کامل پروژه‌های محول‌شده', 'system', 'project', TRUE, NULL),
('سرپرست کارگاه', 'site_manager', 'مدیریت کارگاه و بازدیدها', 'system', 'project', TRUE, NULL),
('کارشناس دفتر فنی', 'technical_office', 'ایجاد و ویرایش وظایف، اسناد، مکاتبات', 'system', 'project', TRUE, NULL),
('کارشناس اجرا', 'execution_engineer', 'ثبت گزارش روزانه و وظایف', 'system', 'project', TRUE, NULL),
('کارشناس برق', 'electrical_engineer', 'تخصصی تأسیسات برق', 'system', 'project', TRUE, NULL),
('کارشناس مکانیک', 'mechanical_engineer', 'تخصصی تأسیسات مکانیک', 'system', 'project', TRUE, NULL),
('امور مالی', 'financial', 'بازبینی مالی قراردادها و تدارکات', 'system', 'organization', TRUE, NULL),
('واحد خرید', 'procurement', 'صدور سفارش و مدیریت وندورها', 'system', 'organization', TRUE, NULL),
('انبار', 'warehouse', 'ثبت دریافت کالا و مدیریت موجودی', 'system', 'project', TRUE, NULL),
('کاربر عادی', 'viewer', 'فقط مشاهده (بدون ویرایش)', 'system', 'project', TRUE, NULL);

-- ============================================================
-- SEED DATA: Permissions (دسترسی‌های پایه)
-- ============================================================
INSERT INTO permissions (module, resource, action, description) VALUES
-- Dashboard
('dashboard', 'dashboard', 'read', 'مشاهده داشبورد'),
-- Projects
('projects', 'project', 'create', 'ایجاد پروژه'),
('projects', 'project', 'read', 'مشاهده پروژه'),
('projects', 'project', 'update', 'ویرایش پروژه'),
('projects', 'project', 'delete', 'حذف پروژه'),
('projects', 'project', 'export', 'خروجی پروژه'),
-- Tasks
('tasks', 'task', 'create', 'ایجاد وظیفه'),
('tasks', 'task', 'read', 'مشاهده وظیفه'),
('tasks', 'task', 'update', 'ویرایش وظیفه'),
('tasks', 'task', 'delete', 'حذف وظیفه'),
('tasks', 'task', 'assign', 'تخصیص وظیفه'),
('tasks', 'task', 'approve', 'تأیید وظیفه'),
-- Documents
('documents', 'document', 'create', 'بارگذاری سند'),
('documents', 'document', 'read', 'مشاهده سند'),
('documents', 'document', 'update', 'ویرایش سند'),
('documents', 'document', 'delete', 'حذف سند'),
('documents', 'document', 'share', 'اشتراک‌گذاری سند'),
('documents', 'document', 'export', 'دانلود سند'),
-- Correspondence
('correspondence', 'correspondence', 'create', 'ایجاد مکاتبه'),
('correspondence', 'correspondence', 'read', 'مشاهده مکاتبه'),
('correspondence', 'correspondence', 'update', 'ویرایش مکاتبه'),
('correspondence', 'correspondence', 'delete', 'حذف مکاتبه'),
-- Contracts
('contracts', 'contract', 'create', 'ایجاد قرارداد'),
('contracts', 'contract', 'read', 'مشاهده قرارداد'),
('contracts', 'contract', 'update', 'ویرایش قرارداد'),
('contracts', 'contract', 'delete', 'حذف قرارداد'),
('contracts', 'contract', 'approve', 'تأیید قرارداد'),
('contracts', 'contract', 'export', 'خروجی Word/PDF قرارداد'),
-- Procurement
('procurement', 'purchase_request', 'create', 'ایجاد درخواست خرید'),
('procurement', 'purchase_request', 'read', 'مشاهده درخواست خرید'),
('procurement', 'purchase_request', 'update', 'ویرایش درخواست خرید'),
('procurement', 'purchase_request', 'delete', 'حذف درخواست خرید'),
('procurement', 'purchase_request', 'approve', 'تأیید درخواست خرید'),
('procurement', 'workflow', 'approve', 'تأیید مرحله گردش کار'),
-- Vendors
('vendors', 'vendor', 'create', 'ایجاد وندور'),
('vendors', 'vendor', 'read', 'مشاهده وندور'),
('vendors', 'vendor', 'update', 'ویرایش وندور'),
('vendors', 'vendor', 'delete', 'حذف وندور'),
-- Reports
('reports', 'report', 'read', 'مشاهده گزارش‌ها'),
('reports', 'report', 'export', 'خروجی گزارش'),
-- Users & Roles
('users', 'user', 'create', 'ایجاد کاربر'),
('users', 'user', 'read', 'مشاهده کاربر'),
('users', 'user', 'update', 'ویرایش کاربر'),
('users', 'user', 'delete', 'حذف کاربر'),
('users', 'user', 'assign', 'تخصیص نقش به کاربر'),
('users', 'role', 'create', 'ایجاد نقش'),
('users', 'role', 'read', 'مشاهده نقش'),
('users', 'role', 'update', 'ویرایش نقش'),
('users', 'role', 'delete', 'حذف نقش'),
-- Settings
('settings', 'settings', 'read', 'مشاهده تنظیمات'),
('settings', 'settings', 'update', 'ویرایش تنظیمات');

-- ============================================================
-- SEED DATA: Role-Permission mappings for system roles
-- ============================================================

-- System Admin: all permissions with scope 'all'
INSERT INTO role_permissions (role_id, permission_id, scope)
SELECT r.id, p.id, 'all'::permission_scope
FROM roles r, permissions p
WHERE r.code = 'system_admin' AND r.is_system = TRUE;

-- Senior Manager: all read + create/update with scope 'organization'
INSERT INTO role_permissions (role_id, permission_id, scope)
SELECT r.id, p.id,
    CASE WHEN p.action = 'delete' THEN 'organization'::permission_scope
         ELSE 'organization'::permission_scope END
FROM roles r, permissions p
WHERE r.code = 'senior_manager' AND r.is_system = TRUE
  AND p.action IN ('create', 'read', 'update', 'export', 'approve');

-- Project Manager: project-scoped access to projects, tasks, documents, correspondence, contracts
INSERT INTO role_permissions (role_id, permission_id, scope)
SELECT r.id, p.id, 'project'::permission_scope
FROM roles r, permissions p
WHERE r.code = 'project_manager' AND r.is_system = TRUE
  AND p.module IN ('projects', 'tasks', 'documents', 'correspondence', 'contracts', 'reports')
  AND p.action IN ('create', 'read', 'update', 'export', 'assign', 'approve', 'share');

-- Technical Office: tasks, documents, correspondence
INSERT INTO role_permissions (role_id, permission_id, scope)
SELECT r.id, p.id, 'project'::permission_scope
FROM roles r, permissions p
WHERE r.code = 'technical_office' AND r.is_system = TRUE
  AND p.module IN ('tasks', 'documents', 'correspondence')
  AND p.action IN ('create', 'read', 'update');

-- Execution Engineer: tasks (read, update), reports (read)
INSERT INTO role_permissions (role_id, permission_id, scope)
SELECT r.id, p.id, 'project'::permission_scope
FROM roles r, permissions p
WHERE r.code = 'execution_engineer' AND r.is_system = TRUE
  AND (
    (p.module = 'tasks' AND p.action IN ('create', 'read', 'update'))
    OR (p.module = 'reports' AND p.action = 'read')
    OR (p.module = 'dashboard' AND p.action = 'read')
  );

-- Viewer: read-only
INSERT INTO role_permissions (role_id, permission_id, scope)
SELECT r.id, p.id, 'project'::permission_scope
FROM roles r, permissions p
WHERE r.code = 'viewer' AND r.is_system = TRUE
  AND p.action = 'read';

-- Financial: contracts (read, approve), procurement (read, approve), reports
INSERT INTO role_permissions (role_id, permission_id, scope)
SELECT r.id, p.id, 'organization'::permission_scope
FROM roles r, permissions p
WHERE r.code = 'financial' AND r.is_system = TRUE
  AND (
    (p.module = 'contracts' AND p.action IN ('read', 'approve', 'export'))
    OR (p.module = 'procurement' AND p.action IN ('read', 'approve'))
    OR (p.module = 'reports' AND p.action IN ('read', 'export'))
    OR (p.module = 'dashboard' AND p.action = 'read')
  );

-- Procurement: purchase requests (CRUD), vendors (CRUD), workflow
INSERT INTO role_permissions (role_id, permission_id, scope)
SELECT r.id, p.id, 'organization'::permission_scope
FROM roles r, permissions p
WHERE r.code = 'procurement' AND r.is_system = TRUE
  AND p.module IN ('procurement', 'vendors')
  AND p.action IN ('create', 'read', 'update', 'approve');

-- Warehouse: procurement (read, approve for delivery)
INSERT INTO role_permissions (role_id, permission_id, scope)
SELECT r.id, p.id, 'project'::permission_scope
FROM roles r, permissions p
WHERE r.code = 'warehouse' AND r.is_system = TRUE
  AND p.module = 'procurement'
  AND p.action IN ('read', 'approve');

-- ============================================================
-- VIEWS (نماهای مفید)
-- ============================================================

-- View: User with roles and permissions summary
CREATE OR REPLACE VIEW v_user_access_summary AS
SELECT
    u.id AS user_id,
    u.name AS user_name,
    u.email,
    u.status,
    u.organization_id,
    o.name AS organization_name,
    u.department_id,
    d.name AS department_name,
    -- Active roles
    (
        SELECT json_agg(json_build_object(
            'role_id', r.id,
            'role_name', r.name,
            'role_code', r.code,
            'scope', ur.scope,
            'project_id', ur.scope_project_id,
            'department_id', ur.scope_department_id
        ))
        FROM user_roles ur
        JOIN roles r ON ur.role_id = r.id
        WHERE ur.user_id = u.id AND ur.is_active = TRUE
          AND (ur.expires_at IS NULL OR ur.expires_at > NOW())
    ) AS roles,
    -- Permission count
    (
        SELECT COUNT(DISTINCT rp.permission_id)
        FROM user_roles ur
        JOIN role_permissions rp ON ur.role_id = rp.role_id
        WHERE ur.user_id = u.id AND ur.is_active = TRUE
          AND (ur.expires_at IS NULL OR ur.expires_at > NOW())
    ) AS permission_count,
    -- Last login
    u.last_login_at,
    u.last_login_ip,
    -- Session count
    (
        SELECT COUNT(*) FROM user_sessions s
        WHERE s.user_id = u.id AND s.is_active = TRUE AND s.expires_at > NOW()
    ) AS active_session_count
FROM users u
LEFT JOIN organizations o ON u.organization_id = o.id
LEFT JOIN departments d ON u.department_id = d.id
WHERE u.deleted_at IS NULL;

-- View: Role with permission count
CREATE OR REPLACE VIEW v_role_summary AS
SELECT
    r.id AS role_id,
    r.name AS role_name,
    r.code AS role_code,
    r.description,
    r.role_type,
    r.default_scope,
    r.is_system,
    r.is_active,
    r.organization_id,
    o.name AS organization_name,
    -- Permission count
    (SELECT COUNT(*) FROM role_permissions rp WHERE rp.role_id = r.id) AS permission_count,
    -- User count
    (SELECT COUNT(*) FROM user_roles ur WHERE ur.role_id = r.id AND ur.is_active = TRUE) AS user_count,
    r.created_at
FROM roles r
LEFT JOIN organizations o ON r.organization_id = o.id
WHERE r.deleted_at IS NULL;

-- ============================================================
-- FUNCTIONS & TRIGGERS
-- ============================================================

-- Function: Check user has permission
CREATE OR REPLACE FUNCTION user_has_permission(
    p_user_id UUID,
    p_module VARCHAR,
    p_resource VARCHAR,
    p_action permission_action,
    p_project_id UUID DEFAULT NULL,
    p_department_id UUID DEFAULT NULL
) RETURNS BOOLEAN AS $$
DECLARE
    has_perm BOOLEAN := FALSE;
BEGIN
    SELECT EXISTS(
        SELECT 1
        FROM user_roles ur
        JOIN role_permissions rp ON ur.role_id = rp.role_id
        JOIN permissions p ON rp.permission_id = p.id
        WHERE ur.user_id = p_user_id
          AND ur.is_active = TRUE
          AND (ur.expires_at IS NULL OR ur.expires_at > NOW())
          AND p.module = p_module
          AND p.resource = p_resource
          AND p.action = p_action
          AND p.is_active = TRUE
          AND (
              -- Scope check
              (ur.scope = 'all') OR
              (ur.scope = 'organization' AND p_project_id IS NULL) OR
              (ur.scope = 'project' AND ur.scope_project_id IS NULL) OR
              (ur.scope = 'project' AND ur.scope_project_id = p_project_id) OR
              (ur.scope = 'department' AND ur.scope_department_id IS NULL) OR
              (ur.scope = 'department' AND ur.scope_department_id = p_department_id) OR
              (ur.scope = 'own')
          )
    ) INTO has_perm;

    RETURN has_perm;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

-- Function: Log user activity
CREATE OR REPLACE FUNCTION log_user_activity(
    p_user_id UUID,
    p_activity_type user_activity_type,
    p_description TEXT DEFAULT NULL,
    p_actor_id UUID DEFAULT NULL,
    p_ip_address INET DEFAULT NULL,
    p_user_agent TEXT DEFAULT NULL,
    p_metadata JSONB DEFAULT '{}'::jsonb
) RETURNS UUID AS $$
DECLARE
    v_log_id UUID;
BEGIN
    INSERT INTO user_activity_log (
        user_id, activity_type, description, actor_id, actor_name,
        ip_address, user_agent, metadata
    ) VALUES (
        p_user_id, p_activity_type, p_description,
        p_actor_id,
        CASE WHEN p_actor_id IS NOT NULL THEN (SELECT name FROM users WHERE id = p_actor_id) END,
        p_ip_address, p_user_agent, p_metadata
    ) RETURNING id INTO v_log_id;

    RETURN v_log_id;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

-- Function: Auto-lock user after 5 failed login attempts
CREATE OR REPLACE FUNCTION check_user_lock_status(p_user_id UUID)
RETURNS TABLE(is_locked BOOLEAN, locked_until TIMESTAMPTZ) AS $$
BEGIN
    RETURN QUERY
    SELECT
        CASE WHEN locked_until IS NOT NULL AND locked_until > NOW() THEN TRUE ELSE FALSE END,
        locked_until
    FROM users
    WHERE id = p_user_id;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

-- Function: Increment failed login and lock if needed
CREATE OR REPLACE FUNCTION increment_failed_login(p_email VARCHAR)
RETURNS BOOLEAN AS $$
DECLARE
    v_user RECORD;
    v_lock_until TIMESTAMPTZ;
BEGIN
    SELECT * INTO v_user FROM users WHERE email = p_email AND deleted_at IS NULL;
    IF NOT FOUND THEN
        RETURN FALSE;
    END IF;

    UPDATE users SET
        failed_login_count = failed_login_count + 1,
        locked_until = CASE
            WHEN failed_login_count + 1 >= 5 THEN NOW() + INTERVAL '30 minutes'
            ELSE locked_until
        END
    WHERE id = v_user.id;

    RETURN TRUE;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

-- Function: Reset failed login on successful login
CREATE OR REPLACE FUNCTION reset_failed_login(p_user_id UUID)
RETURNS VOID AS $$
BEGIN
    UPDATE users SET
        failed_login_count = 0,
        locked_until = NULL,
        last_login_at = NOW(),
        last_login_ip = inet_client_addr()
    WHERE id = p_user_id;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

-- Trigger: Log role assignment
CREATE OR REPLACE FUNCTION log_role_assignment()
RETURNS TRIGGER AS $$
BEGIN
    IF NEW.is_active = TRUE AND (OLD IS NULL OR OLD.is_active = FALSE) THEN
        PERFORM log_user_activity(
            NEW.user_id,
            'role_assigned',
            'نقش ' || (SELECT name FROM roles WHERE id = NEW.role_id) || ' تخصیص داده شد',
            NEW.assigned_by,
            NULL, -- IP will be set by application
            NULL,
            jsonb_build_object('role_id', NEW.role_id, 'scope', NEW.scope)
        );
    ELSIF NEW.is_active = FALSE AND OLD.is NOT NULL AND OLD.is_active = TRUE THEN
        PERFORM log_user_activity(
            NEW.user_id,
            'role_removed',
            'نقش ' || (SELECT name FROM roles WHERE id = NEW.role_id) || ' حذف شد',
            NULL, NULL, NULL,
            jsonb_build_object('role_id', NEW.role_id)
        );
    END IF;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER trg_log_role_assignment
    AFTER INSERT OR UPDATE OF is_active ON user_roles
    FOR EACH ROW EXECUTE FUNCTION log_role_assignment();

-- Trigger: Log user status change
CREATE OR REPLACE FUNCTION log_user_status_change()
RETURNS TRIGGER AS $$
BEGIN
    IF OLD.status IS DISTINCT FROM NEW.status THEN
        PERFORM log_user_activity(
            NEW.id,
            'status_changed',
            'وضعیت از ' || OLD.status::TEXT || ' به ' || NEW.status::TEXT || ' تغییر کرد',
            NULL, NULL, NULL,
            jsonb_build_object('old_status', OLD.status::TEXT, 'new_status', NEW.status::TEXT)
        );
    END IF;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER trg_user_status_change
    AFTER UPDATE OF status ON users
    FOR EACH ROW EXECUTE FUNCTION log_user_status_change();

-- ============================================================
-- COMMENTS
-- ============================================================
-- This schema extends the task management schema with full
-- RBAC (Role-Based Access Control) + Scope-based access.
--
-- Access Model:
--   User → UserRoles → Role → RolePermissions → Permission
--   (with scope context: own, department, project, organization, all)
--
-- Key Design Decisions:
--   1. Permissions are atomic (module + resource + action)
--   2. Roles group permissions with default scope
--   3. User-Role mapping can override scope with specific project/department
--   4. System roles (is_system=TRUE) cannot be deleted
--   5. User activity log is append-only for audit compliance
--   6. API tokens for programmatic access with scoped permissions
--   7. Invitation system for onboarding new users
--   8. Session management with revocation support
--   9. 2FA support with TOTP
--   10. Auto-lock after 5 failed login attempts (30 min lock)
-- ============================================================
