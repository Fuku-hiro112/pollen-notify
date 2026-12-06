package com.fuku.pollen_notify.repository;

import com.fuku.pollen_notify.entity.NotificationPreference;
import com.fuku.pollen_notify.entity.PollenMeasurement; // TODO:使っていない import → このファイルに PollenMeasurement は出てこないため、読む人が「どこで使うのか」と迷う
import org.springframework.data.jpa.repository.JpaRepository;

import java.util.Optional;

public interface NotificationPreferenceRepository
        extends JpaRepository<NotificationPreference, Long> {
    //MEMO:user.idで設定を探す
    Optional<NotificationPreference> findByUserId(Long userId);
}
