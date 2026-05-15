package org.training.asign3.service;

import org.springframework.stereotype.Service;
import org.springframework.web.reactive.function.client.WebClient;
import org.training.asign3.model.Movie;
import org.training.asign3.model.MovieResponse;

import java.util.ArrayList;
import java.util.List;
import java.util.concurrent.CompletableFuture;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;

@Service
public class MovieService {
    private final WebClient webClient;
    private final ExecutorService executor = Executors.newFixedThreadPool(10);

    public MovieService(WebClient w) { this.webClient = w; }

    public List<Movie> getAllMovies() {
        MovieResponse first = fetchPage(1, null, null);
        List<Movie> all = new ArrayList<>(first.getData());
        List<CompletableFuture<MovieResponse>> futures = new ArrayList<>();
        for (int p = 2; p <= first.getTotal_pages(); p++) {
            final int page = p;
            futures.add(CompletableFuture.supplyAsync(() -> fetchPage(page, null, null), executor));
        }
        for (CompletableFuture<MovieResponse> f : futures) {
            try { all.addAll(f.get().getData()); } catch (Exception ignored) {}
        }
        return all;
    }

    public MovieResponse getMoviesByQuery(Integer page, String name, Integer year) {
        return fetchPage(page == null ? 1 : page, name, year);
    }

    private MovieResponse fetchPage(int page, String name, Integer year) {
        return webClient.get()
                .uri(u -> {
                    u.path("/api/moviesdata/search/").queryParam("page", page);
                    if (name != null && !name.isEmpty()) u.queryParam("Title", name);
                    if (year != null) u.queryParam("Year", year);
                    return u.build();
                })
                .retrieve()
                .bodyToMono(MovieResponse.class)
                .block();
    }
}
