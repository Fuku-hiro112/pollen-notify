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
    void testPollenLevelCheck(int pollenCount, PollenLevel expected){
        PollenLevel actual = PollenLevel.of(pollenCount);
        assertThat(actual).isEqualTo(expected);
    }

    @Test
    void testPollenLevelCheckError(){
        assertThatThrownBy(() -> { PollenLevel.of(-1); })
                .isInstanceOf(IllegalArgumentException.class);
    }
}
