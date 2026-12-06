package com.fuku.pollen_notify.repository;

import com.fuku.pollen_notify.entity.NotificationPreference;
import org.springframework.data.jpa.repository.JpaRepository;

import java.util.Optional;

public interface NotificationPreferenceRepository
        extends JpaRepository<NotificationPreference, Long> {
    //MEMO:user.idで設定を探す
    Optional<NotificationPreference> findByUserId(Long userId);
}
