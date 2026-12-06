package com.fuku.pollen_notify.repository;

import com.fuku.pollen_notify.entity.NotificationPreference;
import com.fuku.pollen_notify.entity.PollenMeasurement; // TODO:使っていない import → このファイルに PollenMeasurement は出てこないため、読む人が「どこで使うのか」と迷う
import org.springframework.data.jpa.repository.JpaRepository;

import java.util.Optional;

public interface NotificationPreferenceRepository
        extends JpaRepository<NotificationPreference, Long> {
    //MEMO:user.idで設定を探す
    // TODO:Optional(1件)だが、user_id に UNIQUE が無く同じユーザーの設定が2件入りうる → 2件あると例外になる。「1人1件」を表で守るか、複数件を返す型にするか決める
    // TODO:引数が long(プリミティブ)→ user.getId() は Long なので、null を渡すと呼んだ側で NullPointerException になる。Entity の id と型をそろえるか検討
    // TODO:引数名 user_id → Java の変数名は userId のようなキャメルケースが慣例(DB の列名とは別)
    Optional<NotificationPreference> findByUserId(long user_id);
}
