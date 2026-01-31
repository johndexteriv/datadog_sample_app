#!/bin/bash

# Script to test all API endpoints
# Make sure the application is running on localhost:8080

BASE_URL="http://localhost:8080"

echo "=== Testing Datadog Sample Application APIs ==="
echo ""

# Health Check
echo "1. Health Check"
curl -s "${BASE_URL}/api/health" | jq .
echo ""

# Users API
echo "2. Get All Users"
curl -s "${BASE_URL}/api/users" | jq .
echo ""

echo "3. Create User"
USER_RESPONSE=$(curl -s -X POST "${BASE_URL}/api/users" \
  -H "Content-Type: application/json" \
  -d '{"name":"Test User","email":"test@example.com","role":"user"}')
echo "$USER_RESPONSE" | jq .
USER_ID=$(echo "$USER_RESPONSE" | jq -r '.id')
echo ""

echo "4. Get User by ID: $USER_ID"
curl -s "${BASE_URL}/api/users/${USER_ID}" | jq .
echo ""

# Products API
echo "5. Get All Products"
curl -s "${BASE_URL}/api/products" | jq .
echo ""

echo "6. Create Product"
PRODUCT_RESPONSE=$(curl -s -X POST "${BASE_URL}/api/products" \
  -H "Content-Type: application/json" \
  -d '{"name":"Test Product","description":"A test product","price":99.99,"stock":10}')
echo "$PRODUCT_RESPONSE" | jq .
PRODUCT_ID=$(echo "$PRODUCT_RESPONSE" | jq -r '.id')
echo ""

echo "7. Get Product by ID: $PRODUCT_ID"
curl -s "${BASE_URL}/api/products/${PRODUCT_ID}" | jq .
echo ""

echo "8. Search Products"
curl -s "${BASE_URL}/api/products/search?query=test" | jq .
echo ""

# Orders API
echo "9. Create Order"
ORDER_RESPONSE=$(curl -s -X POST "${BASE_URL}/api/orders" \
  -H "Content-Type: application/json" \
  -d "{\"userId\":${USER_ID},\"productIds\":[${PRODUCT_ID}],\"totalAmount\":99.99,\"status\":\"pending\"}")
echo "$ORDER_RESPONSE" | jq .
ORDER_ID=$(echo "$ORDER_RESPONSE" | jq -r '.id')
echo ""

echo "10. Get All Orders"
curl -s "${BASE_URL}/api/orders" | jq .
echo ""

echo "11. Get Order by ID: $ORDER_ID"
curl -s "${BASE_URL}/api/orders/${ORDER_ID}" | jq .
echo ""

echo "12. Update Order Status"
curl -s -X PUT "${BASE_URL}/api/orders/${ORDER_ID}/status?status=completed" | jq .
echo ""

# Metrics API
echo "13. Demo Metrics"
curl -s "${BASE_URL}/api/metrics/demo" | jq .
echo ""

echo "14. Custom Metric"
curl -s -X POST "${BASE_URL}/api/metrics/custom?name=test.metric&value=42.5" | jq .
echo ""

# Actuator
echo "15. Actuator Health"
curl -s "${BASE_URL}/actuator/health" | jq .
echo ""

echo "16. Actuator Metrics"
curl -s "${BASE_URL}/actuator/metrics" | jq .
echo ""

echo "=== All API tests completed ==="
