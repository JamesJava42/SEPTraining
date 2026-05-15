package org.training.asign3.repository;

import org.springframework.data.jpa.repository.JpaRepository;
import org.training.asign3.entity.AppUser;

import javax.swing.text.html.Option;
import java.util.Optional;

public interface UserRepository  extends JpaRepository<AppUser, Long> {
    Optional<AppUser> findByUsername(String username);
}
