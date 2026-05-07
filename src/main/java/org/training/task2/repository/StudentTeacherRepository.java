package org.training.task2.repository;

import org.springframework.data.jpa.repository.JpaRepository;
import org.training.task2.entity.StudentTeacher;

import java.util.List;

public interface StudentTeacherRepository extends JpaRepository<StudentTeacher, Long> {

    List<StudentTeacher> findByStudentId(Long studentId);

    boolean existsByStudentIdAndTeacherId(Long studentId, Long teacherId);
}