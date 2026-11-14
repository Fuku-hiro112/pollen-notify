package com.fuku.pollen_notify.client;

import org.springframework.stereotype.Component;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.web.client.RestClient;
import org.springframework.http.MediaType;

@Component
public class DiscordNotificationSender implements NotificationSender {

    private final RestClient restClient;

    /** 設定 {@code discord.webhook-url} を宛先にした HTTP クライアント({@link RestClient})を作る。 */
    public DiscordNotificationSender(@Value("${discord.webhook-url}") String webhookUrl) {
        this.restClient = RestClient.create(webhookUrl);
    }

    /**
     * Discord の Webhook へ、{@code {"content": メッセージ}} の JSON を POST して通知する。
     * Discord が 4xx/5xx を返した場合は、例外がそのまま呼び出し元へ伝わる(ここでは処理しない)。
     */
    @Override
    public void send(String message) {
        restClient.post()
                .contentType(MediaType.APPLICATION_JSON)
                .body(new DiscordWebhookRequest(message))
                .retrieve()
                .toBodilessEntity();
    }
}
