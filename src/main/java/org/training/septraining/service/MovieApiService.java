package org.training.septraining.service;

import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.stereotype.Service;
import org.springframework.web.client.RestTemplate;
import org.training.septraining.models.Movie;
import org.training.septraining.models.MovieResponse;

import java.util.ArrayList;
import java.util.List;
import java.util.concurrent.Callable;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Future;

@Service
public class MovieApiService {

    /*The service get calls parllel request to @RestTemplate and @ExecutorService
    @RestTemplate : Http get request to call all movies pages
    @ExecutorService(Thread Pool) : based on the query @parms  filtered request to the movies api

     */
    private static final String BASE_URL = "https://jsonmock.hackerrank.com/api/moviesdata/search";

    /*
    the beans are created and now they got autowired
     */

    @Autowired
    private RestTemplate restTemplate;
    @Autowired
    private ExecutorService executorService;

    public List<Movie> getAllMovies() throws  Exception{
        String url = BASE_URL + "?page=1";

        MovieResponse firstPage =  restTemplate.getForObject(url, MovieResponse.class);
        int totalPages =  firstPage.getTotal_pages();

        //callable task : which to iterate around the pages to vie the data

        List<Callable<List<Movie>>> tasks = new ArrayList<>(); //storing the pages

        while(totalPages > 0){
            final int page = totalPages;
            tasks.add(()->
            {
             String pageUrl = BASE_URL+ "?page="+page;
             MovieResponse movieData = restTemplate.getForObject(pageUrl,MovieResponse.class);
             return movieData.getData();
            });

            totalPages--;
        }

        List<Future<List<Movie>>> futures = executorService.invokeAll(tasks);

        List<Movie> allMovies = new ArrayList<>();
        for(Future<List<Movie>> future : futures){
            allMovies.addAll(future.get());

        }
        return allMovies;


    }


    //Method - 2  with query parms
    public List<Movie> serachMovie(String title,String year,Integer page) throws  Exception{
        StringBuilder url  = new StringBuilder(BASE_URL + "?");
        if(title != null && !title.isEmpty()){
            url.append("Title=").append(title).append("&");
        }
        if(year != null && !year.isEmpty()){
            url.append("Year=").append(year).append("&");
        }
        if(page != null){
            url.append("page=").append(page);
            MovieResponse movieResponse = restTemplate.getForObject(url.toString(),MovieResponse.class);
            return movieResponse.getData();
        }

        url.append("page=1");
        MovieResponse firstpage=  restTemplate.getForObject(url.toString(),MovieResponse.class);
        int tpages = firstpage.getTotal_pages();
        final String baseUrl = BASE_URL+ "?"+
                (title != null? "Title="+title+"&" : "" )+
                (year != null? "Year="+year+"&" : "");
        List<Callable<List<Movie>>> tasks = new ArrayList<>();
        for(int p =1;p < tpages; p++){
            int pg = p;
            tasks.add(
                    ()-> {
                    MovieResponse movieResponse =       restTemplate.getForObject(baseUrl + "page=" + pg, MovieResponse.class);
                   return movieResponse.getData();
                    }
            );
        }

        List<Future<List<Movie>>> futuresmovie = executorService.invokeAll(tasks);
        List<Movie> allMovies = new ArrayList<>();
        for(Future<List<Movie>> movie : futuresmovie){
            allMovies.addAll(movie.get());

        }
        return allMovies;

    }


}
