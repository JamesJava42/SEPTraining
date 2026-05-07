package org.training.task2.repository;
import org.springframework.data.jpa.repository.JpaRepository;
import org.training.task2.entity.Teacher;

public interface TeacherRepository extends JpaRepository<Teacher, Long> {
}