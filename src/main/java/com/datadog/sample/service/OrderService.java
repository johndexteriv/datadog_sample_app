package com.datadog.sample.service;

import com.datadog.sample.model.Order;
import datadog.trace.api.Trace;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.stereotype.Service;

import java.util.ArrayList;
import java.util.List;
import java.util.concurrent.ConcurrentHashMap;
import java.util.concurrent.atomic.AtomicLong;

@Service
public class OrderService {
    private static final Logger logger = LoggerFactory.getLogger(OrderService.class);
    private final ConcurrentHashMap<Long, Order> orders = new ConcurrentHashMap<>();
    private final AtomicLong idGenerator = new AtomicLong(1);

    @Trace(operationName = "order.service.getAllOrders")
    public List<Order> getAllOrders() {
        logger.debug("Retrieving all orders");
        return new ArrayList<>(orders.values());
    }

    @Trace(operationName = "order.service.getOrderById")
    public Order getOrderById(Long id) {
        logger.debug("Retrieving order with id: {}", id);
        return orders.get(id);
    }

    @Trace(operationName = "order.service.createOrder")
    public Order createOrder(Order order) {
        logger.debug("Creating order for user: {}", order.getUserId());
        order.setId(idGenerator.getAndIncrement());
        orders.put(order.getId(), order);
        return order;
    }

    @Trace(operationName = "order.service.updateOrderStatus")
    public Order updateOrderStatus(Long id, String status) {
        logger.debug("Updating order {} status to: {}", id, status);
        Order order = orders.get(id);
        if (order != null) {
            order.setStatus(status);
            return order;
        }
        return null;
    }
}
