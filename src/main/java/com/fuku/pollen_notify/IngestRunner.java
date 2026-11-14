package com.fuku.pollen_notify;
import com.fuku.pollen_notify.service.PollenIngestService;
import org.springframework.boot.CommandLineRunner;
import org.springframework.context.annotation.Profile;
import org.springframework.stereotype.Component;

import java.time.LocalDate;
import java.time.format.DateTimeFormatter;

// test駆動用で残す
@Component
@Profile("dev")
public class IngestRunner implements CommandLineRunner {

    private final PollenIngestService service;

    /** 取り込みサービスを Spring から受け取る(コンストラクタ注入)。 */
    public IngestRunner(PollenIngestService service) {   // 依存注入
        this.service = service;
    }


    /**
     * アプリ起動時に1回だけ動く、開発用(profile=dev)の取り込み実行。
     * 観測期間内の固定日(2026-03-01)・固定地点(27123)で取り込みを呼び、動作確認に使う。
     */
    @Override
    public void run(String... args) throws Exception {
        String nowDate = LocalDate.of(2026,3,1).format(DateTimeFormatter.ofPattern("yyyyMMdd"));
        service.ingest("27123", nowDate);
    }

}