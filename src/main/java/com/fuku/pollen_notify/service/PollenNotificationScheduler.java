package com.fuku.pollen_notify.service;

import com.fuku.pollen_notify.client.NotificationSender;
import com.fuku.pollen_notify.entity.PollenMeasurement;
import org.springframework.scheduling.annotation.Scheduled;
import org.springframework.stereotype.Component;
import com.fuku.pollen_notify.repository.PollenMeasurementRepository;
import org.springframework.web.client.HttpClientErrorException;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;

import java.io.IOException;
import java.time.Instant;
import java.time.LocalDate;
import java.time.ZoneId;
import java.time.format.DateTimeFormatter;
import java.util.Optional;

@Component
public class PollenNotificationScheduler {
    private final PollenIngestService ingestService;
    private final NotificationDecision decision;
    private final NotificationSender sender;
    private final PollenMeasurementRepository measurementRepo;
    private static final Logger log = LoggerFactory.getLogger(PollenNotificationScheduler.class);// @Slf4jで省略出来るが、今回は学習目的のため記載する

    // ...コンストラクタで注入...
    /** 取り込み・判定・通知に必要な部品を Spring から受け取る(コンストラクタ注入)。 */
    PollenNotificationScheduler(PollenIngestService ingestService,
                                NotificationDecision decision,
                                NotificationSender sender,
                                PollenMeasurementRepository measurementRepo){
        this.ingestService = ingestService;
        this.decision = decision;
        this.sender = sender;
        this.measurementRepo = measurementRepo;
    }

    private static final String CITY_CODE = "27123";
    private static final String MESSAGE = "花粉は%s（現在 %s 個/m³）";
    private static final String FAILURE_MESSAGE = "【異常】花粉データの取得に失敗しました。ログを確認してください。";
    private static final String OPERATION_TIME = "0 0 7 * * *";
    private static final String ZONE_ID = "Asia/Tokyo";

    /**
     * 毎朝7:00に動く定期ジョブ。「花粉データ取り込み → DBの最新値を取得 → しきい値判定 → Discord通知」を順に行う。
     * <ul>
     *   <li>通知するのは、最新値のレベルが {@link NotificationDecision} のしきい値以上のときだけ。</li>
     *   <li>DBに観測値が1件も無ければ、判定も通知もせずに終わる。</li>
     *   <li>取り込みで {@link HttpClientErrorException.NotFound}(404 = 観測期間外)が出た場合は、info ログを出して終了する(正常扱い。判定・通知には進まない)。</li>
     *   <li>取り込みでそれ以外の例外が出た場合は、error ログを出し、失敗通知を送って終了する(判定には進まない)。</li>
     *   <li>通知の送信失敗は {@link #sendSafely} がログに残すだけで、例外は外へ出さない。</li>
     * </ul>
     */
    @Scheduled(cron = OPERATION_TIME, zone = ZONE_ID)
    public void run() throws IOException{
        /* ★ ingest → 最新の観測値を取得 → 判定 → 通知、の流れ */
        ZoneId zoneId = ZoneId.of(ZONE_ID);
        LocalDate nowLocalDate = LocalDate.now(zoneId);
        String nowDate = nowLocalDate.format(DateTimeFormatter.ofPattern("yyyyMMdd"));
        Instant instant = nowLocalDate.atStartOfDay(zoneId).toInstant();
        try {
            ingestService.ingest(CITY_CODE, nowDate);
        } catch (HttpClientErrorException.NotFound e) {
            // 404 = 観測期間外。正常なので error ではなく info。判定には進まない
            log.info("観測期間外のため取り込みをスキップします。(citycode={}, date={})", CITY_CODE, nowDate);
            return;
        } catch (Exception e) {
            // 想定外の失敗。ログに残し、失敗を通知して、判定には進まない
            log.error("花粉データの取得に失敗しました。", e);
            sendSafely(FAILURE_MESSAGE);
            return;
        }

        Optional<PollenMeasurement> latest = measurementRepo.findFirstByOrderByMeasuredAtDesc();
        // 最新の値がある
        if (latest.isPresent()) {
            // 本日のものであること(0時 丁度を含むようにcompareToを使用)
            if(latest.get().getMeasuredAt().compareTo(instant) >= 0){
                int count = latest.get().getPollenCount();
                PollenLevel pollenLevel = PollenLevel.of(count);
                if (decision.shouldNotify(pollenLevel)) {
                    sendSafely(String.format(MESSAGE, pollenLevel.getLabel(), count));
                }
            }else{
                // 最新値が今日より前 = 今日のデータ無し。正常扱いなので info。判定には進まない
                log.info("今日のデータが無いため判定をスキップします。(citycode={}, date={}, latestMeasuredAt={})",
                        CITY_CODE, nowDate, latest.get().getMeasuredAt());
            }
        }else{
            // DBに観測値が1件も無い。正常扱いなので info。判定には進まない
            log.info("観測値が1件も無いため判定をスキップします。(citycode={}, date={})", CITY_CODE, nowDate);
        }
    }

    /** 通知を送る。送信に失敗してもログに残すだけで、呼び出し元には例外を投げない。 */
    private void sendSafely(String text) {
        try {
            sender.send(text);
        } catch (Exception e) {
            log.error("メッセージを送信できませんでした。", e);
        }
    }
}
