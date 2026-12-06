-- =========================================================================
-- V3: 花粉通知アプリ ユーザー設定スキーマ
-- =========================================================================

-- -------------------------------------------------------------------------
-- ユーザーマスタ
--   ユーザー情報を管理する
-- -------------------------------------------------------------------------
CREATE TABLE users (
    id                    BIGSERIAL    PRIMARY KEY,
    user_name             VARCHAR(64)  NOT NULL,
    created_at            TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at            TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- -------------------------------------------------------------------------
-- ユーザー設定情報
--   notify_pollen_count: これ以上の花粉数の場合通知する
--   notify_time: 通知時間
-- -------------------------------------------------------------------------
CREATE TABLE notification_preferences (
    id                    BIGSERIAL   PRIMARY KEY,
    user_id               BIGINT   NOT NULL
        REFERENCES users(id) UNIQUE,
    observation_point_id  BIGINT      NOT NULL
        REFERENCES observation_points(id),
    notify_pollen_count   INTEGER     NOT NULL,
    notify_time           TIME NOT NULL,
    created_at            TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at            TIMESTAMPTZ NOT NULL DEFAULT NOW()
);