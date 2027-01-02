package com.fuku.pollen_notify.controller;


import com.fuku.pollen_notify.dto.NotificationPreferenceResponse;
import com.fuku.pollen_notify.service.NotificationPreferenceService;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.RestController;

@RestController
public class NotificationPreferenceController {

    private final NotificationPreferenceService service;
    private static final Long USER_ID = 1L; // TODO:課題O でログイン中の人に差し替える

    public NotificationPreferenceController(NotificationPreferenceService service){
        this.service = service;
    }

    @GetMapping("/api/notification-preference")
    public NotificationPreferenceResponse get(){
        return service.get(USER_ID);
    }
}
