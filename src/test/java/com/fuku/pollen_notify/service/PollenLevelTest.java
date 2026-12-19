package com.fuku.pollen_notify.service;

import org.junit.jupiter.api.Test;
import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.CsvSource;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

public class PollenLevelTest {

    @ParameterizedTest
    @CsvSource({
            "0, FEW",
            "9, FEW",
            "10, SLIGHTLY_MANY",
            "29, SLIGHTLY_MANY",
            "30, MANY",
            "49, MANY",
            "50, VERY_MANY"})
    // TODO:(小さい指摘)NotificationDecisionTest と同じく result → expected、pollenLevel → actual にそろえる → 2つのテストで「期待」と「実際」の呼び方が違うと、読むたびに確かめ直すことになる
    void testPollenLevelCheck(int pollenCount, PollenLevel result){
        PollenLevel pollenLevel = PollenLevel.of(pollenCount);
        assertThat(pollenLevel).isEqualTo(result);
    }

    @Test
    void testPollenLevelCheckError(){
        assertThatThrownBy(() -> { PollenLevel.of(-1); })
                .isInstanceOf(IllegalArgumentException.class);
    }
}
