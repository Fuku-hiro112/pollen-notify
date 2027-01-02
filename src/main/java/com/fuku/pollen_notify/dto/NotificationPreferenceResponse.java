package com.fuku.pollen_notify.dto;

import java.time.LocalTime;

public record NotificationPreferenceResponse(
        Long observationPointId,
        int notifyPollenCount,
        LocalTime notifyTime
) {}