package org.training.septraining.controller;

import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.http.ResponseEntity;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.RestController;
import org.training.septraining.models.Movie;
import org.training.septraining.service.MovieApiService;

import java.util.List;

@RestController
@RequestMapping("/api/movies")
public class MovieApiRequests {
    @Autowired
    private MovieApiService movieApiService;

    /*endpoiny for listing all movies

     */
    @GetMapping("/allmovies")
    public ResponseEntity<List<Movie>> getAllMovies() throws  Exception{
        List<Movie> movies = movieApiService.getAllMovies();
        return ResponseEntity.ok(movies);
    }

    /*
    This call based on the filtering the parms and queries
     */

    public ResponseEntity<List<Movie>> searchMovie(
            @RequestParam(required = false) String title,
            @RequestParam(required = false) String year,
            @RequestParam(required = false) Integer page) throws  Exception{
        List<Movie> movies = movieApiService.serachMovie(title,year,page);
        return ResponseEntity.ok(movies);
    }



}
