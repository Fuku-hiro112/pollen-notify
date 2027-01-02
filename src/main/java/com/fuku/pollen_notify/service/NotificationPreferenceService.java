package com.fuku.pollen_notify.service;

import com.fuku.pollen_notify.dto.NotificationPreferenceRequest;
import com.fuku.pollen_notify.dto.NotificationPreferenceResponse;
import com.fuku.pollen_notify.entity.NotificationPreference;
import com.fuku.pollen_notify.repository.NotificationPreferenceRepository;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

// TODO:下の LocalTime と Optional の import は使っていない → 読む人が「どこで使うのか」と探してしまうため消す
import java.time.LocalTime;
import java.util.Optional;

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

    @Transactional
    public void update(Long userId, NotificationPreferenceRequest request){
        NotificationPreference entity = repo.findByUserId(userId).orElseThrow(() -> new IllegalStateException("通知設定がありません: userId=" + userId));
        entity.change(request.observationPointId(),request.notifyPollenCount(), request.notifyTime());
    }
}