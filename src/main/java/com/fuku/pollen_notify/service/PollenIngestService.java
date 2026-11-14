package com.fuku.pollen_notify.service;

import com.fuku.pollen_notify.client.PollenApiClient;
import com.fuku.pollen_notify.dto.PollenCsvRow;
import com.fuku.pollen_notify.entity.ObservationPoint;
import com.fuku.pollen_notify.entity.PollenMeasurement;
import com.fuku.pollen_notify.repository.ObservationPointRepository;
import com.fuku.pollen_notify.repository.PollenMeasurementRepository;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.stereotype.Service;

import java.io.IOException;
import java.util.List;

@Service
public class PollenIngestService {

    private final PollenApiClient client;
    private final ObservationPointRepository pointRepo;
    private final PollenMeasurementRepository measurementRepo;

    // コンストラクタインジェクション（@Autowired不要：引数1コンストラクタは自動注入）
    /** 取り込みに必要な API クライアントとリポジトリを Spring から受け取る。 */
    public PollenIngestService(PollenApiClient client,
                               ObservationPointRepository pointRepo,
                               PollenMeasurementRepository measurementRepo) {
        this.client = client;
        this.pointRepo = pointRepo;
        this.measurementRepo = measurementRepo;
    }

    /**
     * 指定した地点・開始日の花粉データを API から取得し、まだ無いものだけ DB に保存する。
     * <ol>
     *   <li>CSV を取得してパースする。</li>
     *   <li>観測地点を {@code cityCode}(= external_id)で検索する。</li>
     *   <li>欠測値(0未満。例: -9999)を除外し、保存済みの(地点, 観測時刻)も除外する。</li>
     *   <li>残りをエンティティに変換して一括保存する。</li>
     * </ol>
     * 全体が1つのトランザクション。
     *
     * @param cityCode  ポールンロボの citycode。DBの観測地点の external_id と対応する
     * @param startDate 取得開始日(yyyyMMdd)
     * @throws IllegalStateException 該当する観測地点がDBに無いとき
     * @throws IOException           CSV のパースに失敗したとき
     */
    @Transactional
    public void ingest(String cityCode, String startDate) throws IOException {
        String csv = client.fetchRawCsv(cityCode, startDate);     // 1. 取得
        List<PollenCsvRow> rows = client.parse(csv);   // 2. パース
        ObservationPoint point = pointRepo.findByExternalId(cityCode)
                .orElseThrow(() -> new IllegalStateException("観測地点が見つかりません: " + cityCode));

        List<PollenMeasurement> entities = rows.stream()      // ← stream はここ
                .filter(this::isValid)                        //    4. -9999を弾く
                .filter(row -> !measurementRepo.existsByObservationPointAndMeasuredAt(point, row.date()))
                .map(row -> toEntity(row, point)) //    5. 変換
                .toList();

        measurementRepo.saveAll(entities);          // 6. 保存
    }

    // 以下は private の補助メソッド（流れから呼ばれる部品）
    /** 有効な観測値か判定する。0以上なら有効。欠測値(-9999 など負の値)は無効。 */
    private boolean isValid(PollenCsvRow row) { return row.pollen_count() >= 0; }

    // 例：マッパー的なメソッド
    /** CSVの1行を、指定した観測地点に紐づく {@link PollenMeasurement} に変換する。 */
    PollenMeasurement toEntity(PollenCsvRow row, ObservationPoint point) {
        return PollenMeasurement.of(point, row.date(), row.pollen_count());
    }
}