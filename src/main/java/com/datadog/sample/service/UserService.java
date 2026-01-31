package com.datadog.sample.service;

import com.datadog.sample.model.User;
import datadog.trace.api.Trace;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.stereotype.Service;

import java.util.ArrayList;
import java.util.List;
import java.util.concurrent.ConcurrentHashMap;
import java.util.concurrent.atomic.AtomicLong;

@Service
public class UserService {
    private static final Logger logger = LoggerFactory.getLogger(UserService.class);
    private final ConcurrentHashMap<Long, User> users = new ConcurrentHashMap<>();
    private final AtomicLong idGenerator = new AtomicLong(1);

    public UserService() {
        // Initialize with sample data
        createUser(new User(null, "John Doe", "john@example.com", "admin"));
        createUser(new User(null, "Jane Smith", "jane@example.com", "user"));
    }

    @Trace(operationName = "user.service.getAllUsers")
    public List<User> getAllUsers() {
        logger.debug("Retrieving all users");
        return new ArrayList<>(users.values());
    }

    @Trace(operationName = "user.service.getUserById")
    public User getUserById(Long id) {
        logger.debug("Retrieving user with id: {}", id);
        return users.get(id);
    }

    @Trace(operationName = "user.service.createUser")
    public User createUser(User user) {
        logger.debug("Creating user: {}", user.getName());
        user.setId(idGenerator.getAndIncrement());
        users.put(user.getId(), user);
        return user;
    }

    @Trace(operationName = "user.service.updateUser")
    public User updateUser(Long id, User user) {
        logger.debug("Updating user with id: {}", id);
        if (users.containsKey(id)) {
            user.setId(id);
            users.put(id, user);
            return user;
        }
        return null;
    }

    @Trace(operationName = "user.service.deleteUser")
    public boolean deleteUser(Long id) {
        logger.debug("Deleting user with id: {}", id);
        return users.remove(id) != null;
    }
}
