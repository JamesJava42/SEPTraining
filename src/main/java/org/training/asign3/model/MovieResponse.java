package org.training.asign3.model;

import lombok.Data;

import java.util.List;
@Data
public class MovieResponse {
    private int page;
    private int per_page;
    private int total;
    private int total_pages;
    private List<Movie> data;
}
