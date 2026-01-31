package com.datadog.sample.service;

import com.datadog.sample.model.Product;
import datadog.trace.api.Trace;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.stereotype.Service;

import java.math.BigDecimal;
import java.util.ArrayList;
import java.util.List;
import java.util.concurrent.ConcurrentHashMap;
import java.util.concurrent.atomic.AtomicLong;
import java.util.stream.Collectors;

@Service
public class ProductService {
    private static final Logger logger = LoggerFactory.getLogger(ProductService.class);
    private final ConcurrentHashMap<Long, Product> products = new ConcurrentHashMap<>();
    private final AtomicLong idGenerator = new AtomicLong(1);

    public ProductService() {
        // Initialize with sample data
        createProduct(new Product(null, "Laptop", "High-performance laptop", new BigDecimal("999.99"), 10));
        createProduct(new Product(null, "Mouse", "Wireless mouse", new BigDecimal("29.99"), 50));
        createProduct(new Product(null, "Keyboard", "Mechanical keyboard", new BigDecimal("79.99"), 30));
    }

    @Trace(operationName = "product.service.getAllProducts")
    public List<Product> getAllProducts() {
        logger.debug("Retrieving all products");
        return new ArrayList<>(products.values());
    }

    @Trace(operationName = "product.service.getProductById")
    public Product getProductById(Long id) {
        logger.debug("Retrieving product with id: {}", id);
        return products.get(id);
    }

    @Trace(operationName = "product.service.createProduct")
    public Product createProduct(Product product) {
        logger.debug("Creating product: {}", product.getName());
        product.setId(idGenerator.getAndIncrement());
        products.put(product.getId(), product);
        return product;
    }

    @Trace(operationName = "product.service.searchProducts")
    public List<Product> searchProducts(String query) {
        logger.debug("Searching products with query: {}", query);
        String lowerQuery = query.toLowerCase();
        return products.values().stream()
                .filter(p -> p.getName().toLowerCase().contains(lowerQuery) ||
                           p.getDescription().toLowerCase().contains(lowerQuery))
                .collect(Collectors.toList());
    }
}
