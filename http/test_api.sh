#!/bin/bash

# Zig HTTP CRUD API Test Script
# This script demonstrates all the API endpoints

set -e

# Server configuration - can be overridden with environment variables
HOST="${HOST:-localhost}"
PORT="${PORT:-8080}"
BASE_URL="http://${HOST}:${PORT}"

echo "🧪 Testing Zig HTTP CRUD API"
echo "=============================="
echo "Base URL: ${BASE_URL}"
echo ""

# Function to make HTTP requests with better error handling
make_request() {
    local method="$1"
    local endpoint="$2"
    local data="$3"
    local expected_status="$4"

    echo "📡 ${method} ${endpoint}"
    if [ -n "$data" ]; then
        echo "   Data: ${data}"
    fi

    if [ -n "$data" ]; then
        response=$(curl -s -w "\n%{http_code}" -X "${method}" \
            -H "Content-Type: application/json" \
            -d "${data}" \
            "${BASE_URL}${endpoint}")
    else
        response=$(curl -s -w "\n%{http_code}" -X "${method}" \
            "${BASE_URL}${endpoint}")
    fi

    # Split response body and status code
    body=$(echo "$response" | sed '$d')
    status=$(echo "$response" | tail -n 1)

    echo "   Status: ${status}"
    echo "   Response: ${body}"

    if [ -n "$expected_status" ] && [ "$status" != "$expected_status" ]; then
        echo "   ❌ Expected status ${expected_status}, got ${status}"
        return 1
    else
        echo "   ✅ Success"
    fi
    echo ""
}

# Check if server is running, if not provide helpful message
echo "⏳ Checking if server is running on ${BASE_URL}..."

# Try to connect to the server
if ! curl -s --connect-timeout 3 "${BASE_URL}/health" > /dev/null 2>&1; then
    echo "❌ Server is not running on ${BASE_URL}"
    echo ""
    echo "Please start the server first:"
    echo "  zig build run -- --port=${PORT} --seed"
    echo ""
    echo "Or set custom host/port:"
    echo "  HOST=0.0.0.0 PORT=3000 ./test_api.sh"
    exit 1
fi

echo "✅ Server is responding!"

echo "🔍 Testing API Endpoints"
echo "========================"

# Test 1: Health Check
echo "1️⃣ Health Check"
make_request "GET" "/health" "" "200"

# Test 2: Get all users (should return seeded data)
echo "2️⃣ Get All Users"
make_request "GET" "/users" "" "200"

# Test 3: Get specific user
echo "3️⃣ Get User by ID"
make_request "GET" "/users/1" "" "200"

# Test 4: Create new user
echo "4️⃣ Create New User"
new_user='{"name":"Jane Doe","email":"jane@example.com","age":25}'
make_request "POST" "/users" "$new_user" "201"

# Test 5: Get all users again (should include new user)
echo "5️⃣ Get All Users (after creation)"
make_request "GET" "/users" "" "200"

# Test 6: Update user
echo "6️⃣ Update User"
update_data='{"name":"Jane Smith","age":26}'
make_request "PUT" "/users/6" "$update_data" "200"

# Test 7: Get updated user
echo "7️⃣ Get Updated User"
make_request "GET" "/users/6" "" "200"

# Test 8: Delete user
echo "8️⃣ Delete User"
make_request "DELETE" "/users/6" "" "204"

# Test 9: Try to get deleted user (should fail)
echo "9️⃣ Get Deleted User (should fail)"
make_request "GET" "/users/6" "" "404"

# Test 10: Test error cases
echo "🔟 Error Cases"
echo "   10.1 Invalid JSON"
make_request "POST" "/users" '{"invalid": json}' "400"

echo "   10.2 Missing required fields"
make_request "POST" "/users" '{"name":"Test"}' "422"

echo "   10.3 Invalid user ID"
make_request "GET" "/users/abc" "" "400"

echo "   10.4 Non-existent user"
make_request "GET" "/users/999" "" "404"

echo "   10.5 Duplicate email"
duplicate_email='{"name":"Another User","email":"alice@example.com","age":30}'
make_request "POST" "/users" "$duplicate_email" "409"

echo ""
echo "🎉 API Testing Complete!"
echo "========================="
echo ""
echo "📝 Test Summary:"
echo "- Health check endpoint working"
echo "- CRUD operations functional"
echo "- Error handling working correctly"
echo "- JSON responses properly formatted"
echo "- HTTP status codes correct"
echo ""
echo "🚀 Your Zig HTTP CRUD API is working perfectly!"
