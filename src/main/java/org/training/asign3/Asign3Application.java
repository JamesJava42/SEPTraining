package org.training.asign3;

import org.springframework.boot.CommandLineRunner;
import org.springframework.boot.SpringApplication;
import org.springframework.boot.autoconfigure.SpringBootApplication;
import org.springframework.context.annotation.Bean;
import org.springframework.security.crypto.password.PasswordEncoder;
import org.springframework.web.reactive.function.client.WebClient;
import org.training.asign3.entity.AppUser;
import org.training.asign3.repository.UserRepository;

@SpringBootApplication
public class Asign3Application {

    public static void main(String[] args) {
        SpringApplication.run(Asign3Application.class, args);
    }

    @Bean
    public WebClient webClient() {
        return WebClient.builder()
                .baseUrl("https://jsonmock.hackerrank.com")
                .build();
    }

    @Bean
    public CommandLineRunner seedUsers(UserRepository repo, PasswordEncoder enc) {
        return args -> {
            if (repo.count() == 0) {
                repo.save(new AppUser(null, "admin", enc.encode("admin123"), "ROLE_ADMIN"));
                repo.save(new AppUser(null, "user",  enc.encode("user123"),  "ROLE_USER"));
            }
        };
    }
}