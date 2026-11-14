package com.fuku.pollen_notify.client;
import com.fuku.pollen_notify.dto.PollenCsvRow;

import org.apache.commons.csv.CSVFormat;
import org.apache.commons.csv.CSVParser;
import org.apache.commons.csv.CSVRecord;

import org.springframework.beans.factory.annotation.Value;
import org.springframework.stereotype.Component;
import org.springframework.web.client.HttpClientErrorException;
import org.springframework.web.client.RestClient;

import java.io.IOException;

import java.time.Instant;
import java.time.OffsetDateTime;

import java.util.ArrayList;
import java.util.List;

@Component
public class PollenApiClient {

    private final RestClient restClient;

    // base-url を注入して RestClient を組み立てる（@Value か設定クラス。後述）
    /** 設定 {@code pollen-api.base-url} をベースURLにした HTTP クライアント({@link RestClient})を作る。 */
    public PollenApiClient(@Value("${pollen-api.base-url}") String baseUrl) {
        this.restClient = RestClient.create(baseUrl);
    }

    /**
     * 花粉API(ポールンロボ)へ GET し、CSV を文字列のまま取得する。
     * <p>クエリは {@code citycode}(地点)と {@code start}(開始日 yyyyMMdd)。
     * 観測期間外は API が404を返す。4xx({@link HttpClientErrorException})の扱いは作業中(課題Jで決める)。</p>
     *
     * @param cityCode  ポールンロボの citycode
     * @param startDate 取得開始日(yyyyMMdd)
     * @return CSV 全文
     */
    public String fetchRawCsv(String cityCode, String startDate) {
        return restClient.get()
                .uri(uriBuilder ->
                        uriBuilder.queryParam("citycode", cityCode)
                                  .queryParam("start", startDate)
                                  .build())
                .retrieve()
                .body(String.class);   // ← CSVをそのまま文字列で受ける
    }

    // CSV文字列 → List<PollenCsvRow>
    /**
     * CSV 文字列を1行ずつ {@link PollenCsvRow} に変換する。1行目はヘッダとして読み飛ばす。
     * <p>使う列は {@code citycode}・{@code pollen}・{@code date}。{@code date} はオフセット付き日時として読み、
     * {@link Instant} に直す。欠測値(-9999 など)もここでは除外せずそのまま返す(除外は取り込み側)。</p>
     *
     * @throws IOException                          CSV の読み取りに失敗したとき
     * @throws NumberFormatException                {@code pollen} が整数でないとき
     * @throws java.time.format.DateTimeParseException {@code date} の形式が不正なとき
     */
    public List<PollenCsvRow> parse(String csv) throws IOException {
        CSVFormat format = CSVFormat.DEFAULT.builder()
                .setHeader()              // 1行目をヘッダとして扱う（Step 0で確認した形に合わせる）
                .setSkipHeaderRecord(true)
                .build();

        try (CSVParser parser = CSVParser.parse(csv, format)) {
            List<PollenCsvRow> rows = new ArrayList<>();
            for (CSVRecord csvRecord : parser) {
                String cityCode = csvRecord.get("citycode");        // 列名 or インデックス
                int count       = Integer.parseInt(csvRecord.get("pollen"));
                Instant at      = OffsetDateTime.parse(csvRecord.get("date")).toInstant();/* 日時文字列をInstantへ変換（DateTimeFormatter） */
                rows.add(new PollenCsvRow(cityCode, at, count));
            }
            return rows;
        }
    }
}