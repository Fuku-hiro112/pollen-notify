package com.fuku.pollen_notify.entity;

import jakarta.persistence.*;
import lombok.AccessLevel;
import lombok.EqualsAndHashCode;
import lombok.Getter;
import lombok.NoArgsConstructor;

import java.time.Instant;
import java.time.LocalTime;

@Entity
@Table(name = "notification_preferences")
@EqualsAndHashCode(of = "id")
@NoArgsConstructor(access = AccessLevel.PROTECTED)
@Getter
public class NotificationPreference {
    @Id
    @GeneratedValue(
            strategy = GenerationType.SEQUENCE,
            generator = "notification_preferences_id_seq"
    )
    @SequenceGenerator(
            name = "notification_preferences_id_seq",
            sequenceName = "notification_preferences_id_seq",
            allocationSize = 1
    )
    @Column
    private Long id;

    @Column(name = "user_id",nullable = false,unique = true)
    private Long userId;

    @Column(name = "observation_point_id",nullable=false)
    private Long observationPointId;

    @Column(name = "notify_pollen_count",nullable=false)
    private int notifyPollenCount;

    @Column(name = "notify_time",nullable=false)
    private LocalTime notifyTime;

    @Column(name = "created_at",nullable=false)
    private Instant createdAt;

    @Column(name = "updated_at",nullable=false)
    private Instant updatedAt;

    /** DBへ新規保存される直前に Hibernate/JPA から呼ばれ、作成日時に現在時刻を入れる。 */
    @PrePersist
    void onCreate() {
        this.createdAt = Instant.now();
        onUpdated();
    }

    @PreUpdate
    void onUpdated() {
        this.updatedAt = Instant.now();
    }

    /**
     * 通知設定を作る(生成の入口)。コンストラクタは外から呼べないので、作成はここを通す。
     *
     * @param user ユーザー
     * @param observationPointId 地点ID
     * @param notifyPollenCount 通知花粉数
     * @param notifyTime 通知時間
     * @return NotificationPreference 通知設定
     * @throws IllegalArgumentException
     *          <ul>
     *              <li>{@code observationPointId} が0以下のとき </li>
     *              <li>{@code notifyPollenCount} が0以下のとき </li>
     *              <li>{@code user.getId()} がNullのとき</li>
     *          </ul>
     * @throws NullPointerException 以下のいずれかがNullのとき
     *          <ul>
     *              <li>{@code user}</li>
     *              <li>{@code notifyTime}</li>
     *              <li>{@code observationPointId}</li>
     *          </ul>
     */
    public static NotificationPreference of(User user,Long observationPointId, int notifyPollenCount, LocalTime notifyTime) {
        if(user == null) throw new NullPointerException("user");
        else{ if(user.getId() == null) throw new IllegalArgumentException("user must be saved first: id is not assigned yet");}
        if(observationPointId == null) throw new NullPointerException("observationPointId");
        // 地点の id は 1 から振られる(BIGSERIAL)ので、0 の地点は無い。そのため、0以下の場合エラーとする。
        if(observationPointId <= 0) throw new IllegalArgumentException("observationPointId must be > 0 but was " + observationPointId);
        if(notifyPollenCount <= 0)  throw new IllegalArgumentException("notifyPollenCount must be > 0 but was " + notifyPollenCount);
        if(notifyTime == null)      throw new NullPointerException("notifyTime");

        NotificationPreference notificationPreference = new NotificationPreference();
        notificationPreference.userId = user.getId();
        notificationPreference.observationPointId = observationPointId;
        notificationPreference.notifyPollenCount = notifyPollenCount;
        notificationPreference.notifyTime = notifyTime;
        return notificationPreference;
    }

    public void change(Long observationPointId, int notifyPollenCount, LocalTime notifyTime){
        throw new UnsupportedOperationException("change は未実装");

        // 1. 値を確かめる: of() から、observationPointId・notifyPollenCount・notifyTime の if を写す(全部で4行。user の2行は不要)
        // 2. 値を入れる: 3項目とも this.notifyTime = notifyTime; の形で書く
    }
}