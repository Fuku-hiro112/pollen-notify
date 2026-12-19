package com.fuku.pollen_notify.service;

import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.CsvSource;

import static org.assertj.core.api.Assertions.assertThat;

public class NotificationDecisionTest {

    private NotificationDecision notificationDecision = new NotificationDecision();

    @ParameterizedTest
    @CsvSource({
            "FEW, false",
            "SLIGHTLY_MANY, true",
            "MANY, true",
            "VERY_MANY, true"})
    void testShouldNotify(PollenLevel pollenLevel, boolean expected){
        boolean actual = notificationDecision.shouldNotify(pollenLevel);
        assertThat(actual).isEqualTo(expected);
    }
}
