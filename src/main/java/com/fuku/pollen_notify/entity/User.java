package com.fuku.pollen_notify.entity;

import jakarta.persistence.*;
import lombok.AccessLevel;
import lombok.Getter;
import lombok.EqualsAndHashCode;
import lombok.NoArgsConstructor;

import java.time.Instant;

@Entity
@Table(name = "users")
@EqualsAndHashCode(of = "id")
@NoArgsConstructor(access = AccessLevel.PROTECTED)
@Getter
public class User {
    @Id
    @GeneratedValue(
            strategy = GenerationType.SEQUENCE,
            generator = "users_id_seq"
    )
    @SequenceGenerator(
            name = "users_id_seq",
            sequenceName = "users_id_seq",
            allocationSize = 1
    )
    @Column
    private Long id;

    @Column(name = "user_name",nullable = false,length = 64)
    private String userName;

    @Column(name = "created_at",nullable=false)
    private Instant createdAt;

    @Column(name = "updated_at",nullable=false)
    private Instant updatedAt;

    /** DBへ新規保存される直前に Hibernate/JPA から呼ばれ、作成日時に現在時刻を入れる。 */
    @PrePersist
    void onCreate() {
        this.createdAt = Instant.now();
        this.updatedAt = Instant.now();
    }

    @PreUpdate
    void onUpdated() {
        this.updatedAt = Instant.now();
    }

    /**
     * ユーザーを作る(生成の入口)。コンストラクタは外から呼べないので、作成はここを通す。
     *
     * @param userName ユーザー名
     * @throws IllegalArgumentException {@code userName} がNull/空白,64文字より大きいとき
     */
    public static User of(String userName) {
        // TODO:65文字以上のときのメッセージが「blank or null」→ 原因は長さなので、ログを読んだ人が空の入力を疑ってしまう
        // TODO:(任意) length() は絵文字を2と数える → 33文字の絵文字名は弾かれるが、DB の VARCHAR(64) は64文字まで入る。文字数を数える別の String のメソッドがある
        if (userName == null || userName.isBlank()) {
            throw new IllegalArgumentException("userName is blank or null");
        }else if (userName.length() > 64){
            // users.user_nameはVARCHAR(64)のため、６４文字より大きい場合はエラー
            throw new IllegalArgumentException("userName is blank or null");
        }
        User user = new User();
        user.userName = userName;
        return user;
    }
}