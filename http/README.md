# Zig HTTP CRUD API

A complete REST API implementation in Zig featuring full CRUD operations for user management. This project demonstrates modern API design patterns, JSON handling, and HTTP server implementation using only Zig's standard library.

## Features

- ✅ Full CRUD operations (Create, Read, Update, Delete)
- ✅ RESTful API design
- ✅ JSON request/response handling
- ✅ Input validation and error handling
- ✅ Thread-safe in-memory storage
- ✅ CORS support
- ✅ Health check endpoint
- ✅ Request logging
- ✅ Command-line interface
- ✅ Comprehensive test suite (14 tests covering all components)
- ✅ Pure Zig implementation (no external dependencies)
- ✅ Low-level socket handling for maximum performance

## Quick Start

### Prerequisites
- Zig 0.15.1 or later

### Build and Run

```bash
# Clone or navigate to the project directory
cd http

# Build the project
zig build

# Run with default settings (localhost:8080)
zig build run

# Run with sample data
zig build run -- --seed

# Run with custom port and sample data
zig build run -- --port=3000 --seed

# Run on all interfaces with sample data
zig build run -- --host=0.0.0.0 --port=8080 --seed
```

### Command Line Options

```bash
--host=HOST    Set the host address (default: 127.0.0.1)
--port=PORT    Set the port number (default: 8080)
--seed         Seed the database with sample users
-h, --help     Show help message
```

### Run Tests

```bash
# Run all 14 tests
zig build test

# Run tests with detailed output
zig build test --summary all
```

## API Documentation

### Base URL
```
http://localhost:8080
```

### Endpoints

#### Health Check
```http
GET /health
```

**Response:**
```json
{
  "success": true,
  "data": {
    "status": "healthy",
    "users_count": 5,
    "timestamp": 1703123456
  }
}
```

#### Get All Users
```http
GET /users
```

**Response:**
```json
{
  "success": true,
  "data": [
    {
      "id": 1,
      "name": "Alice Johnson",
      "email": "alice@example.com",
      "age": 28,
      "created_at": 1703123456
    }
  ]
}
```

#### Get User by ID
```http
GET /users/{id}
```

**Response:**
```json
{
  "success": true,
  "data": {
    "id": 1,
    "name": "Alice Johnson",
    "email": "alice@example.com",
    "age": 28,
    "created_at": 1703123456
  }
}
```

#### Create User
```http
POST /users
Content-Type: application/json

{
  "name": "John Doe",
  "email": "john@example.com",
  "age": 30
}
```

**Response (201 Created):**
```json
{
  "success": true,
  "data": {
    "id": 6,
    "name": "John Doe",
    "email": "john@example.com",
    "age": 30,
    "created_at": 1703123456
  }
}
```

#### Update User
```http
PUT /users/{id}
Content-Type: application/json

{
  "name": "John Smith",
  "age": 31
}
```

**Response:**
```json
{
  "success": true,
  "data": {
    "id": 1,
    "name": "John Smith",
    "email": "john@example.com",
    "age": 31,
    "created_at": 1703123456
  }
}
```

#### Delete User
```http
DELETE /users/{id}
```

**Response (204 No Content):**
```
(empty response body)
```

### Error Responses

All error responses follow this format:

```json
{
  "success": false,
  "error": "Error message description"
}
```

**HTTP Status Codes:**
- `200` - OK
- `201` - Created
- `204` - No Content
- `400` - Bad Request
- `404` - Not Found
- `409` - Conflict (e.g., email already exists)
- `422` - Unprocessable Entity (validation errors)
- `500` - Internal Server Error

## Example Usage

### Using curl

```bash
# Check server health
curl http://localhost:8080/health

# Get all users
curl http://localhost:8080/users

# Create a new user
curl -X POST http://localhost:8080/users \
  -H "Content-Type: application/json" \
  -d '{"name":"Jane Doe","email":"jane@example.com","age":25}'

# Get user by ID
curl http://localhost:8080/users/1

# Update user
curl -X PUT http://localhost:8080/users/1 \
  -H "Content-Type: application/json" \
  -d '{"name":"Jane Smith","age":26}'

# Delete user
curl -X DELETE http://localhost:8080/users/1
```

### Test the API

You can test the API manually or use the provided test script:

```bash
# Make the test script executable and run it
chmod +x test_api.sh
./test_api.sh
```

### Using JavaScript (fetch)

```javascript
// Get all users
const users = await fetch('http://localhost:8080/users')
  .then(res => res.json());

// Create a user
const newUser = await fetch('http://localhost:8080/users', {
  method: 'POST',
  headers: { 'Content-Type': 'application/json' },
  body: JSON.stringify({
    name: 'John Doe',
    email: 'john@example.com',
    age: 30
  })
}).then(res => res.json());

// Update a user
const updatedUser = await fetch('http://localhost:8080/users/1', {
  method: 'PUT',
  headers: { 'Content-Type': 'application/json' },
  body: JSON.stringify({
    name: 'John Smith',
    age: 31
  })
}).then(res => res.json());

// Delete a user
await fetch('http://localhost:8080/users/1', {
  method: 'DELETE'
});
```

## Project Structure

```
http/
├── src/
│   ├── main.zig          # Entry point and CLI
│   ├── root.zig          # Library exports
│   ├── server.zig        # HTTP server and request handling
│   ├── user.zig          # User model and validation
│   └── storage.zig       # In-memory storage with thread safety
├── build.zig             # Build configuration
├── build.zig.zon         # Package configuration
├── test_api.sh           # API testing script
├── examples.json         # Example payloads and responses
├── TEST_SUMMARY.md       # Detailed test documentation
└── README.md             # This file
```

## Data Validation

### User Model
- **name**: Required, non-empty string
- **email**: Required, must contain '@' symbol
- **age**: Required, must be between 1 and 150

### Validation Errors
- Invalid or missing fields return `422 Unprocessable Entity`
- Duplicate email addresses return `409 Conflict`
- Malformed JSON returns `400 Bad Request`

## Thread Safety

The storage layer uses mutexes to ensure thread-safe operations:
- Concurrent reads are safe
- Write operations are properly synchronized
- Memory management is handled safely across threads

## Implementation Details

### HTTP Server
- Built using Zig's low-level socket API (`std.posix.socket`)
- Manual HTTP request parsing for minimal overhead
- No external dependencies - pure Zig implementation
- Direct JSON string building for maximum performance

### Storage Layer
- Thread-safe HashMap with mutex protection
- Automatic ID generation for new users
- Email uniqueness validation
- Comprehensive error handling

### Performance Considerations

- **In-Memory Storage**: All data is stored in RAM for fast access
- **Single-Threaded**: Server handles requests sequentially (easily extensible to multi-threaded)
- **No Persistence**: Data is lost when server stops (can be extended with database support)
- **Minimal Allocations**: Efficient memory usage with arena allocators
- **Suitable for**: Development, testing, prototyping, high-performance APIs

## Extending the API

### Adding New Endpoints

1. Add route handler in `router.zig`
2. Implement business logic
3. Add appropriate tests
4. Update documentation

### Adding Persistence

To add database persistence:

1. Create a new storage backend (e.g., `database.zig`)
2. Implement the same interface as `UserStorage`
3. Update `Server.init()` to use the new storage
4. Add database configuration options

### Adding Authentication

1. Create middleware in `router.zig`
2. Add authentication headers validation
3. Implement JWT or session-based auth
4. Protect endpoints as needed

## Requirements

- **Zig**: Version 0.15.1 or later
- **OS**: Linux, macOS, or Windows (POSIX socket support required)
- **Memory**: Minimal (depends on user count, ~1KB per user)
- **Network**: Available port for HTTP server (default: 8080)

## Contributing

1. Fork the repository
2. Create a feature branch
3. Make your changes
4. Add tests for new functionality
5. Ensure all tests pass: `zig build test`
6. Submit a pull request

## License

This project is provided as an educational example. Feel free to use and modify as needed.

## Troubleshooting

### Common Issues

**Port already in use:**
```bash
# Use a different port
zig build run -- --port=3001
```

**Permission denied (port < 1024):**
```bash
# Use a port >= 1024 or run with sudo (not recommended)
zig build run -- --port=8080
```

**Build errors:**
```bash
# Clean and rebuild
rm -rf zig-cache zig-out
zig build
```

### Testing

Run the comprehensive test suite:
```bash
# Run all 14 unit tests
zig build test

# Run tests with detailed summary
zig build test --summary all

# Test the API with sample requests
./test_api.sh
```

### Debugging

The server logs all requests with timing information. For more detailed debugging:
- Check the request parsing in `server.zig`
- Verify JSON payloads match the expected format
- Use curl with `-v` flag for detailed HTTP information

## Key Features Demonstrated

This implementation showcases several important Zig concepts:

- **Memory Management**: Proper allocation and deallocation patterns
- **Error Handling**: Comprehensive error types and propagation
- **Standard Library**: Effective use of HashMap, ArrayList, and networking APIs
- **JSON Processing**: Manual serialization for performance
- **Thread Safety**: Mutex usage for concurrent access
- **Testing**: Comprehensive test suite with 14 tests covering validation, storage, server, and error handling

## What's Next?

This example demonstrates core concepts. For production use, consider:

- **Database Integration**: PostgreSQL, SQLite, or other persistent storage
- **Authentication**: JWT tokens, session management, API keys
- **Rate Limiting**: Request throttling and abuse protection
- **Configuration**: Environment-based config management
- **Logging**: Structured logging with different levels
- **Metrics**: Performance monitoring and health checks
- **API Versioning**: Backwards compatibility and evolution
- **Input Sanitization**: Additional security measures
- **Pagination**: Efficient handling of large datasets
- **Caching**: Redis or in-memory caching for performance
- **Multi-threading**: Async I/O and worker pools
- **Deployment**: Docker containers and cloud deployment