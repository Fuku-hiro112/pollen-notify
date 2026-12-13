package com.fuku.pollen_notify.service;

import lombok.Getter;

public enum PollenLevel {
    FEW(0, "少ないでしょう"),
    SLIGHTLY_MANY(10, "やや多いでしょう"),
    MANY(30, "多いでしょう"),
    VERY_MANY(50, "非常に多いでしょう");

    @Getter
    private final int lowerBound;
    @Getter
    private final String label;

    /** 各レベルの下限値(個/m³)と、通知文に使う表示ラベルを設定する。 */
    PollenLevel(int lowerBound, String label) {
        this.lowerBound = lowerBound;
        this.label = label;
    }

    /**
     * 花粉数(個/m³)から対応するレベルを返す。下限値は FEW=0、SLIGHTLY_MANY=10、MANY=30、VERY_MANY=50。
     *
     * @throws IllegalArgumentException 花粉数が負のとき
     */
    public static PollenLevel of(int pollenCount) {
        // pollenCountに対応するレベルを選ぶロジック
        if(VERY_MANY.lowerBound <= pollenCount) {
            return VERY_MANY;
        } else if (MANY.lowerBound <= pollenCount) {
            return MANY;
        } else if (SLIGHTLY_MANY.lowerBound <= pollenCount) {
            return SLIGHTLY_MANY;
        } else if (FEW.lowerBound <= pollenCount) {
            return FEW;
        } else { //FIXME: FEW.lowerBound の定義を0から変えた場合エラー内容と辻褄が合わなくなる
            throw new IllegalArgumentException("pollenCount must be >= 0 but was " + pollenCount);
        }
    }
}