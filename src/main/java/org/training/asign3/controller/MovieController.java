package org.training.asign3.controller;

import org.springframework.security.access.prepost.PreAuthorize;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.RestController;
import org.training.asign3.model.Movie;
import org.training.asign3.model.MovieResponse;
import org.training.asign3.service.MovieService;

import java.util.List;

@RestController
@RequestMapping("/movies")
public class MovieController {
    private final MovieService service;
    public MovieController(MovieService s) { this.service = s; }

    @GetMapping(params = "movieName")
    @PreAuthorize("hasAnyRole('USER','ADMIN')")
    public MovieResponse byQuery(
            @RequestParam(required = false) Integer page,
            @RequestParam String movieName,
            @RequestParam(required = false) Integer year) {
        return service.getMoviesByQuery(page, movieName, year);
    }

    @GetMapping
    @PreAuthorize("hasRole('ADMIN')")
    public List<Movie> all() { return service.getAllMovies(); }
}
