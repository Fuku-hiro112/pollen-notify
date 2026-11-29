package com.fuku.pollen_notify.entity;

import jakarta.persistence.*;
import lombok.AccessLevel;
import lombok.Getter;
import lombok.EqualsAndHashCode;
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

    @Column(name = "user_id",nullable = false)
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
     * @throws IllegalArgumentException
     *              <p>{@code observationPointId} が0以下のとき </p>
     *              <p>@code notifyPollenCount} が0以下のとき </p>
     * @throws  NullPointerException
     *              <p>{@code user} がNullのとき </p>
     *              <p>{@code notifyTime} がNullのとき </p>
     */
    // TODO:@throws に抜けがある → 保存前の User は IllegalArgumentException、observationPointId の null は NullPointerException を投げる。書かないと、呼ぶ側がその例外に備えられない
    // TODO:Javadoc の 「\n」 は改行にならず、そのまま文字として表示される。Javadoc で改行や箇条書きにするタグを調べる
    public static NotificationPreference of(User user,Long observationPointId, int notifyPollenCount, LocalTime notifyTime) {
        if(user == null) throw new NullPointerException("user");
        // TODO:(任意) user の確認が notifyTime の else の中にある → 時刻の条件を直すときに一緒に変わってしまう。ほかの確認と同じ並びにすると読みやすい
        else{ if(user.getId() == null) throw new IllegalArgumentException("user must be saved first: id is not assigned yet");}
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
}
