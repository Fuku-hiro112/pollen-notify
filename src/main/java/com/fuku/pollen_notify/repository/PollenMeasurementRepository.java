package com.fuku.pollen_notify.repository;

import com.fuku.pollen_notify.entity.PollenMeasurement;
import com.fuku.pollen_notify.entity.ObservationPoint;
import org.springframework.data.jpa.repository.JpaRepository;

import java.time.Instant;
import java.util.Optional;

public interface PollenMeasurementRepository
        extends JpaRepository<PollenMeasurement, Long> {
    /** 指定した観測地点・観測時刻の観測値が、すでに保存済みか(重複保存の防止に使う)。 */
    boolean existsByObservationPointAndMeasuredAt(ObservationPoint point, Instant measuredAt);
    /** 観測時刻が最も新しい観測値を1件返す。1件も無ければ空。現状は全地点が対象(下の FIXME 参照)。 */
    Optional<PollenMeasurement> findFirstByOrderByMeasuredAtDesc(); //FIXME: 全地点の中での最新 地点が増えた場合地点で絞る方が良い
}