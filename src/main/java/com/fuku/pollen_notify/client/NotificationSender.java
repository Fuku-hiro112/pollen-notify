package com.fuku.pollen_notify.client;

public interface NotificationSender {
    /**
     * メッセージを通知先へ送る。送り先(Discord など)ごとの実装はこのインターフェースの裏に隠す。
     *
     * @param message 送る本文
     */
    void send(String message);
}
