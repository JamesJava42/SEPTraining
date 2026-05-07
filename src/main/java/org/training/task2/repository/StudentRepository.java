package org.training.task2.repository;

import org.springframework.data.jpa.repository.JpaRepository;
import org.training.task2.entity.Student;

public interface StudentRepository extends JpaRepository<Student, Long> {

    boolean existsByEmail(String email);
}