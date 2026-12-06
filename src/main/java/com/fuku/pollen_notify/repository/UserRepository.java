package com.fuku.pollen_notify.repository;

import com.fuku.pollen_notify.entity.User;
import org.springframework.data.jpa.repository.JpaRepository;

public interface UserRepository
        extends JpaRepository<User, Long> {
    //MEMO:idがあるか、idから取得はjpaに既存で存在するため記載する必要はない
}
