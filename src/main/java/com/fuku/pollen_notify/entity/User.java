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
        onUpdated();
    }

    @PreUpdate
    void onUpdated() {
        this.updatedAt = Instant.now();
    }

    /**
     * ユーザーを作る(生成の入口)。コンストラクタは外から呼べないので、作成はここを通す。
     *
     * @param userName ユーザー名
     * @return User ユーザー
     * @throws IllegalArgumentException {@code userName} がNull/空白,64文字より大きいとき
     */
    public static User of(String userName) {
        if (userName == null || userName.isBlank()) {
            throw new IllegalArgumentException("userName is blank or null");
        }else if (userName.codePointCount(0, userName.length()) > 64){ // MEMO:絵文字・特殊文字を含めて正確に数える方法
            // users.user_nameはVARCHAR(64)のため、６４文字より大きい場合はエラー
            throw new IllegalArgumentException("userName must be 64 characters or less");
        }
        User user = new User();
        user.userName = userName;
        return user;
    }
}