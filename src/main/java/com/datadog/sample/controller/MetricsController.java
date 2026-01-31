package com.datadog.sample.controller;

import datadog.trace.api.Trace;
import io.micrometer.core.instrument.Counter;
import io.micrometer.core.instrument.MeterRegistry;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.http.ResponseEntity;
import org.springframework.web.bind.annotation.*;

import java.util.HashMap;
import java.util.Map;
import java.util.Random;

@RestController
@RequestMapping("/api/metrics")
public class MetricsController {
    private static final Logger logger = LoggerFactory.getLogger(MetricsController.class);
    private final Counter requestCounter;
    private final Random random = new Random();

    @Autowired
    public MetricsController(MeterRegistry meterRegistry) {
        this.requestCounter = Counter.builder("sample_app.requests")
                .description("Total number of requests")
                .tag("endpoint", "metrics")
                .register(meterRegistry);
    }

    @GetMapping("/demo")
    @Trace(operationName = "metrics.demo")
    public ResponseEntity<Map<String, Object>> demoMetrics() {
        logger.info("Demo metrics endpoint called");
        requestCounter.increment();
        
        Map<String, Object> response = new HashMap<>();
        response.put("message", "Metrics demo endpoint");
        response.put("counter", requestCounter.count());
        response.put("randomValue", random.nextInt(100));
        return ResponseEntity.ok(response);
    }

    @PostMapping("/custom")
    @Trace(operationName = "metrics.custom")
    public ResponseEntity<Map<String, String>> customMetric(@RequestParam String name, 
                                                             @RequestParam(defaultValue = "1") double value) {
        logger.info("Custom metric created: {} = {}", name, value);
        requestCounter.increment();
        
        Map<String, String> response = new HashMap<>();
        response.put("status", "Metric recorded");
        response.put("name", name);
        response.put("value", String.valueOf(value));
        return ResponseEntity.ok(response);
    }
}
