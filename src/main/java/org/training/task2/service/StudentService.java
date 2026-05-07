package org.training.task2.service;

import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;
import org.training.task2.dto.StudentRequest;
import org.training.task2.dto.StudentResponse;
import org.training.task2.dto.TeacherResponse;
import org.training.task2.entity.Student;
import org.training.task2.entity.StudentTeacher;
import org.training.task2.exception.ResourceNotFoundException;
import org.training.task2.repository.StudentRepository;
import org.training.task2.repository.StudentTeacherRepository;

import java.util.List;

@Service
public class StudentService {

    private final StudentRepository studentRepository;
    private final StudentTeacherRepository studentTeacherRepository;

    public StudentService(
            StudentRepository studentRepository,
            StudentTeacherRepository studentTeacherRepository
    ) {
        this.studentRepository = studentRepository;
        this.studentTeacherRepository = studentTeacherRepository;
    }

    @Transactional(readOnly = true)
    public List<StudentResponse> getAllStudents() {
        return studentRepository.findAll()
                .stream()
                .map(this::toStudentResponse)
                .toList();
    }

    @Transactional(readOnly = true)
    public StudentResponse getStudentById(Long id) {
        Student student = getStudentEntityById(id);
        return toStudentResponse(student);
    }

    @Transactional
    public StudentResponse createStudent(StudentRequest request) {
        if (studentRepository.existsByEmail(request.getEmail())) {
            throw new IllegalArgumentException("Email already exists");
        }

        Student student = new Student(
                request.getFirstName(),
                request.getLastName(),
                request.getEmail()
        );

        Student savedStudent = studentRepository.save(student);

        return toStudentResponse(savedStudent);
    }

    @Transactional
    public StudentResponse updateStudent(Long id, StudentRequest request) {
        Student student = getStudentEntityById(id);

        student.setFirstName(request.getFirstName());
        student.setLastName(request.getLastName());
        student.setEmail(request.getEmail());

        Student updatedStudent = studentRepository.save(student);

        return toStudentResponse(updatedStudent);
    }

    @Transactional
    public void deleteStudent(Long id) {
        Student student = getStudentEntityById(id);
        studentRepository.delete(student);
    }

    @Transactional(readOnly = true)
    public List<TeacherResponse> getTeachersByStudentId(Long studentId) {
        if (!studentRepository.existsById(studentId)) {
            throw new ResourceNotFoundException("Student not found with id: " + studentId);
        }

        List<StudentTeacher> studentTeachers =
                studentTeacherRepository.findByStudentId(studentId);

        return studentTeachers.stream()
                .map(StudentTeacher::getTeacher)
                .map(teacher -> new TeacherResponse(
                        teacher.getId(),
                        teacher.getFirstName(),
                        teacher.getLastName(),
                        teacher.getSubject()
                ))
                .toList();
    }

    private Student getStudentEntityById(Long id) {
        return studentRepository.findById(id)
                .orElseThrow(() -> new ResourceNotFoundException(
                        "Student not found with id: " + id
                ));
    }

    private StudentResponse toStudentResponse(Student student) {
        return new StudentResponse(
                student.getId(),
                student.getFirstName(),
                student.getLastName(),
                student.getEmail()
        );
    }
}
