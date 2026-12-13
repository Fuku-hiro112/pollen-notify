package com.fuku.pollen_notify.service;

import org.springframework.stereotype.Component;

@Component
public class NotificationDecision {
    private static final int NOTIFY_FROM_COUNT = PollenLevel.SLIGHTLY_MANY.getLowerBound();

    /**
     * 通知すべきか判定する。花粉数下限値が通知開始レベルの({@code SLIGHTLY_MANY}、「やや多い」)花粉数以上なら true。
     */
    public boolean shouldNotify(PollenLevel pollenLevel) { return pollenLevel.getLowerBound() >= NOTIFY_FROM_COUNT;}
}