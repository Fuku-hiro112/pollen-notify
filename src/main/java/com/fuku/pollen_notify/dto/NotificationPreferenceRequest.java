package com.fuku.pollen_notify.dto;

import java.time.LocalTime;

public record NotificationPreferenceRequest (
        Long observationPointId,
        Integer notifyPollenCount,
        LocalTime notifyTime
) {}
