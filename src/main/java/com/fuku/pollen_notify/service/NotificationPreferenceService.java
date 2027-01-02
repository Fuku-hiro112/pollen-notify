package com.fuku.pollen_notify.service;

import com.fuku.pollen_notify.dto.NotificationPreferenceResponse;
import com.fuku.pollen_notify.entity.NotificationPreference;
import com.fuku.pollen_notify.repository.NotificationPreferenceRepository;
import org.springframework.stereotype.Service;

@Service
public class NotificationPreferenceService {

    private final NotificationPreferenceRepository repo;

    public NotificationPreferenceService(NotificationPreferenceRepository repo) {
        this.repo = repo;
    }

    public NotificationPreferenceResponse get(Long userId) {
        NotificationPreference pref = repo.findByUserId(userId)
                                          .orElseThrow(() -> new IllegalStateException("通知設定がありません: userId=" + userId));
        return new NotificationPreferenceResponse(
                pref.getObservationPointId(),   // pref から地点ID
                pref.getNotifyPollenCount(),   // pref から個数
                pref.getNotifyTime()    // pref から時刻
        );
    }
}
