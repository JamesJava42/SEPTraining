INSERT INTO students (first_name, last_name, email)
VALUES
    ('John', 'Smith', 'john.smith@example.com'),
    ('Maria', 'Garcia', 'maria.garcia@example.com');

INSERT INTO teachers (first_name, last_name, subject)
VALUES
    ('Robert', 'Brown', 'Math'),
    ('Emily', 'Davis', 'Science');

INSERT INTO student_teacher (student_id, teacher_id)
VALUES
    (1, 1),
    (1, 2),
    (2, 2);