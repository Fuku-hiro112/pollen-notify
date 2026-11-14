package com.fuku.pollen_notify.entity;

import jakarta.persistence.*;
import lombok.EqualsAndHashCode;
import lombok.Getter;
import lombok.NoArgsConstructor;
import lombok.AccessLevel;

import java.time.Instant;

@Entity
@Table(name = "pollen_measurements",uniqueConstraints = @UniqueConstraint(columnNames = {"observation_point_id", "measured_at"}))
@Getter
@NoArgsConstructor(access = AccessLevel.PROTECTED)
@EqualsAndHashCode(of = "id")
public class PollenMeasurement {
    @Id
    @GeneratedValue(
            strategy = GenerationType.SEQUENCE,
            generator = "pollen_measurements_id_seq"
        )
    @SequenceGenerator(
            name = "pollen_measurements_id_seq",
            sequenceName = "pollen_measurements_id_seq",
            allocationSize = 1
        )
    @Column
    private Long id;

    @ManyToOne(fetch = FetchType.LAZY, optional = false)
    @JoinColumn(name = "observation_point_id", nullable = false)
    private ObservationPoint observationPoint;

    @Column(name = "measured_at",nullable=false)
    private Instant measuredAt;

    @Column(name = "pollen_count",nullable = false)
    private int pollenCount;

    @Column(name = "created_at" ,nullable=false)
    private Instant createdAt;

    /** DBへ新規保存される直前に Hibernate/JPA から呼ばれ、作成日時に現在時刻を入れる。 */
    @PrePersist
    void onCreate() {
        this.createdAt = Instant.now();
    }

    /**
     * 観測値を作る(生成の入口)。コンストラクタは外から呼べないので、作成はここを通す。
     *
     * @param observationPoint 観測地点
     * @param at               観測時刻
     * @param count            花粉数(個/m³)。0以上
     * @throws IllegalArgumentException {@code count} が負のとき
     */
    public static PollenMeasurement of(ObservationPoint observationPoint, Instant at, int count) {
        if (count < 0) {
            throw new IllegalArgumentException("pollenCount must be >= 0 but was " + count);
        }
        PollenMeasurement pollenMeasurement = new PollenMeasurement();
        pollenMeasurement.observationPoint = observationPoint;
        pollenMeasurement.measuredAt       = at;
        pollenMeasurement.pollenCount      = count;
        return pollenMeasurement;
    }
}
