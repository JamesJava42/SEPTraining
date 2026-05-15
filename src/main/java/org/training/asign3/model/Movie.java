package org.training.asign3.model;

import com.fasterxml.jackson.annotation.JsonProperty;
import lombok.Data;

@Data
public class Movie {
    @JsonProperty("Title") private String title;
    @JsonProperty("Year")  private int year;
    private String imdbID;
}
