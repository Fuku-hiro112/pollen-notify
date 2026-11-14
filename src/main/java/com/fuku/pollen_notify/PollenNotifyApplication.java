package com.fuku.pollen_notify;

import org.springframework.boot.SpringApplication;
import org.springframework.boot.autoconfigure.SpringBootApplication;
import org.springframework.scheduling.annotation.EnableScheduling;

@SpringBootApplication
@EnableScheduling
public class PollenNotifyApplication {

	/** アプリの起動点。Spring Boot を起動する({@code @EnableScheduling} により定期実行も有効になる)。 */
	public static void main(String[] args) {
		SpringApplication.run(PollenNotifyApplication.class, args);
	}

}
