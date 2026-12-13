package com.fuku.pollen_notify.service;

import org.springframework.stereotype.Component;

@Component
public class NotificationDecision {
    private static final int NOTIFY_FROM_COUNT = PollenLevel.SLIGHTLY_MANY.getLowerBound();

    // TODO:Javadoc の「花粉数が」→ 比べているのは実際の花粉数ではなく、レベルの下限値。課題Nで実際の花粉数と比べる形に変えるとき、今もそうだと取り違えやすい
    /**
     * 通知すべきか判定する。花粉数が通知開始レベルの({@code SLIGHTLY_MANY}、「やや多い」)花粉数以上なら true。
     */
    public boolean shouldNotify(PollenLevel pollenLevel) { return pollenLevel.getLowerBound() >= NOTIFY_FROM_COUNT;}
}