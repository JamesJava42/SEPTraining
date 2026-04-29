package org.training.septraining.service;

import org.apache.catalina.Executor;
import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Configuration;
import org.springframework.web.client.RestTemplate;

import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;

@Configuration
public class AppConfig {

    /*
    As of this @bean creations
    they are the 3rd party source - so we make @Bean instantiate
    @RestTemplate:

    @ExecutorService :
        this is the thread_pool config bean method , initiate total ex
     */

    @Bean
    public RestTemplate restTemplate(){
        return new RestTemplate();
    }
    @Bean
    public ExecutorService executorService(){
        return Executors.newFixedThreadPool(10);
    }
}
