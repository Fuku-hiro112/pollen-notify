WITH active_users AS(
    INSERT INTO users (user_name)
    VALUES ('山田 太郎')
    RETURNING id
)
INSERT INTO notification_preferences (user_id, observation_point_id, notify_pollen_count, notify_time)
SELECT au.id, op.id, '10', '07:00'
FROM observation_points op,
    active_users au
WHERE op.external_id = '27123';