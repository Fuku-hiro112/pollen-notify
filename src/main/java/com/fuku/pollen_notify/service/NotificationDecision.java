package com.fuku.pollen_notify.service;

import org.springframework.stereotype.Component;

@Component
public class NotificationDecision {
    private static final PollenLevel NOTIFY_FROM_LEVEL = PollenLevel.SLIGHTLY_MANY;

    /**
     * 通知すべきか判定する。花粉レベルが通知開始レベル({@code SLIGHTLY_MANY}、「やや多い」)以上なら true。
     * 比較は enum の宣言順に依存する({@link PollenLevel} の並び順を変えると結果が変わる)。
     */
    public boolean shouldNotify(PollenLevel pollenLevel) { return pollenLevel.compareTo(NOTIFY_FROM_LEVEL) >= 0;}
}