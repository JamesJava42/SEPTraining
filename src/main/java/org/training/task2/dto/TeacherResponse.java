package org.training.task2.dto;

public class TeacherResponse {

    private Long id;
    private String firstName;
    private String lastName;
    private String subject;

    public TeacherResponse(Long id, String firstName, String lastName, String subject) {
        this.id = id;
        this.firstName = firstName;
        this.lastName = lastName;
        this.subject = subject;
    }

    public Long getId() {
        return id;
    }

    public String getFirstName() {
        return firstName;
    }

    public String getLastName() {
        return lastName;
    }

    public String getSubject() {
        return subject;
    }
}
