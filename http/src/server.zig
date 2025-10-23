const std = @import("std");
const net = std.net;
const UserStorage = @import("storage.zig").UserStorage;
const Allocator = std.mem.Allocator;

pub const Server = struct {
    storage: UserStorage,
    allocator: Allocator,
    address: net.Address,

    const Self = @This();

    pub fn init(allocator: Allocator, host: []const u8, port: u16) !Self {
        const storage = UserStorage.init(allocator);

        const address = net.Address.parseIp(host, port) catch |err| {
            std.debug.print("Failed to parse address {s}:{}: {}\n", .{ host, port, err });
            return err;
        };

        return Self{
            .storage = storage,
            .allocator = allocator,
            .address = address,
        };
    }

    pub fn deinit(self: *Self) void {
        self.storage.deinit();
    }

    pub fn start(self: *Self) !void {
        const socket = try std.posix.socket(std.posix.AF.INET, std.posix.SOCK.STREAM, std.posix.IPPROTO.TCP);
        defer std.posix.close(socket);

        const reuse_addr = std.mem.toBytes(@as(c_int, 1));
        try std.posix.setsockopt(socket, std.posix.SOL.SOCKET, std.posix.SO.REUSEADDR, &reuse_addr);

        try std.posix.bind(socket, &self.address.any, self.address.getOsSockLen());
        try std.posix.listen(socket, 128);

        std.debug.print("🚀 Server running on http://{s}:{}\n", .{ "127.0.0.1", self.address.getPort() });
        std.debug.print("📋 Available endpoints:\n", .{});
        std.debug.print("  GET    /health        - Health check\n", .{});
        std.debug.print("  GET    /users         - Get all users\n", .{});
        std.debug.print("  POST   /users         - Create new user\n", .{});
        std.debug.print("  GET    /users/:id     - Get user by ID\n", .{});
        std.debug.print("  PUT    /users/:id     - Update user\n", .{});
        std.debug.print("  DELETE /users/:id     - Delete user\n", .{});
        std.debug.print("\n", .{});

        try self.acceptLoop(socket);
    }

    fn acceptLoop(self: *Self, socket: std.posix.socket_t) !void {
        while (true) {
            var client_addr: net.Address = undefined;
            var client_addr_len: std.posix.socklen_t = @sizeOf(net.Address);

            const client_socket = std.posix.accept(socket, &client_addr.any, &client_addr_len, 0) catch |err| {
                std.debug.print("Error accepting connection: {}\n", .{err});
                continue;
            };
            defer std.posix.close(client_socket);

            self.handleConnection(client_socket) catch |err| {
                std.debug.print("Error handling connection: {}\n", .{err});
            };
        }
    }

    fn handleConnection(self: *Self, socket: std.posix.socket_t) !void {
        var buf: [4096]u8 = undefined;
        const bytes_read = try std.posix.recv(socket, &buf, 0);

        if (bytes_read == 0) return;

        const request_str = buf[0..bytes_read];

        // Parse HTTP request
        var lines = std.mem.splitSequence(u8, request_str, "\r\n");
        const request_line = lines.next() orelse return;

        var parts = std.mem.splitSequence(u8, request_line, " ");
        const method = parts.next() orelse return;
        const path = parts.next() orelse return;

        // Find body (after empty line)
        var body: []const u8 = "";
        var found_empty_line = false;
        while (lines.next()) |line| {
            if (line.len == 0) {
                found_empty_line = true;
                break;
            }
        }

        if (found_empty_line) {
            if (lines.next()) |body_line| {
                body = body_line;
            }
        }

        const start_time = std.time.nanoTimestamp();

        // Route the request
        const response = try self.routeRequest(method, path, body);

        // Send response
        _ = try std.posix.send(socket, response, 0);

        // Log the request
        const end_time = std.time.nanoTimestamp();
        const duration_ms = @as(f64, @floatFromInt(end_time - start_time)) / 1_000_000.0;
        std.debug.print("{s} {s} - {d:.2}ms\n", .{ method, path, duration_ms });
    }

    fn routeRequest(self: *Self, method: []const u8, path: []const u8, body: []const u8) ![]const u8 {
        // Handle CORS preflight
        if (std.mem.eql(u8, method, "OPTIONS")) {
            return try self.createResponse("200 OK", "application/json", "{\"success\":true}");
        }

        // Health check
        if (std.mem.eql(u8, path, "/health")) {
            const user_count = self.storage.getUserCount();
            const health_json = try std.fmt.allocPrint(self.allocator, "{{\"success\":true,\"data\":{{\"status\":\"healthy\",\"users_count\":{},\"timestamp\":{}}}}}", .{ user_count, std.time.timestamp() });
            defer self.allocator.free(health_json);
            return try self.createResponse("200 OK", "application/json", health_json);
        }

        // Users endpoints
        if (std.mem.startsWith(u8, path, "/users")) {
            const remaining_path = path[6..]; // Remove "/users"

            if (remaining_path.len == 0 or std.mem.eql(u8, remaining_path, "/")) {
                // /users - collection endpoints
                if (std.mem.eql(u8, method, "GET")) {
                    return try self.handleGetAllUsers();
                } else if (std.mem.eql(u8, method, "POST")) {
                    return try self.handleCreateUser(body);
                }
            } else if (remaining_path[0] == '/') {
                // /users/{id} - individual user endpoints
                const id_str = remaining_path[1..];
                const user_id = std.fmt.parseInt(u32, id_str, 10) catch {
                    return try self.createErrorResponse("400 Bad Request", "Invalid user ID");
                };

                if (std.mem.eql(u8, method, "GET")) {
                    return try self.handleGetUser(user_id);
                } else if (std.mem.eql(u8, method, "PUT")) {
                    return try self.handleUpdateUser(user_id, body);
                } else if (std.mem.eql(u8, method, "DELETE")) {
                    return try self.handleDeleteUser(user_id);
                }
            }
        }

        return try self.createErrorResponse("404 Not Found", "Resource not found");
    }

    fn handleGetAllUsers(self: *Self) ![]const u8 {
        const users = self.storage.getAllUsers(self.allocator) catch {
            return try self.createErrorResponse("500 Internal Server Error", "Failed to get users");
        };
        defer self.allocator.free(users);

        // Build JSON string manually - calculate total size and allocate
        var total_size: usize = 20; // Base size for {"success":true,"data":[]}
        for (users) |user| {
            total_size += 100 + user.name.len + user.email.len; // Approximate size per user
        }

        var json_buffer = try self.allocator.alloc(u8, total_size);
        defer self.allocator.free(json_buffer);
        var json_len: usize = 0;

        const prefix = "{\"success\":true,\"data\":[";
        @memcpy(json_buffer[json_len .. json_len + prefix.len], prefix);
        json_len += prefix.len;

        for (users, 0..) |user, i| {
            if (i > 0) {
                json_buffer[json_len] = ',';
                json_len += 1;
            }
            const user_str = try std.fmt.bufPrint(json_buffer[json_len..], "{{\"id\":{},\"name\":\"{s}\",\"email\":\"{s}\",\"age\":{},\"created_at\":{}}}", .{ user.id, user.name, user.email, user.age, user.created_at });
            json_len += user_str.len;
        }

        const suffix = "]}";
        @memcpy(json_buffer[json_len .. json_len + suffix.len], suffix);
        json_len += suffix.len;

        const response_json = try self.allocator.dupe(u8, json_buffer[0..json_len]);
        defer self.allocator.free(response_json);
        return try self.createResponse("200 OK", "application/json", response_json);
    }

    fn handleGetUser(self: *Self, user_id: u32) ![]const u8 {
        const user = self.storage.getUserById(user_id) orelse {
            return try self.createErrorResponse("404 Not Found", "User not found");
        };

        const user_json = try std.fmt.allocPrint(self.allocator, "{{\"success\":true,\"data\":{{\"id\":{},\"name\":\"{s}\",\"email\":\"{s}\",\"age\":{},\"created_at\":{}}}}}", .{ user.id, user.name, user.email, user.age, user.created_at });
        defer self.allocator.free(user_json);
        return try self.createResponse("200 OK", "application/json", user_json);
    }

    fn handleCreateUser(self: *Self, body: []const u8) ![]const u8 {
        if (body.len == 0) {
            return try self.createErrorResponse("400 Bad Request", "Request body is required");
        }

        // Parse JSON manually for simplicity
        const CreateUserRequest = @import("user.zig").CreateUserRequest;
        const parsed = std.json.parseFromSlice(CreateUserRequest, self.allocator, body, .{}) catch {
            return try self.createErrorResponse("400 Bad Request", "Invalid JSON format");
        };
        defer parsed.deinit();

        const user = self.storage.createUser(parsed.value) catch |err| {
            const error_message = switch (err) {
                error.EmailAlreadyExists => "Email already exists",
                error.InvalidName => "Invalid name provided",
                error.InvalidEmail => "Invalid email provided",
                error.InvalidEmailFormat => "Invalid email format",
                error.InvalidAge => "Invalid age provided",
                else => "Failed to create user",
            };
            const status = switch (err) {
                error.EmailAlreadyExists => "409 Conflict",
                error.InvalidName, error.InvalidEmail, error.InvalidEmailFormat, error.InvalidAge => "422 Unprocessable Entity",
                else => "500 Internal Server Error",
            };
            return try self.createErrorResponse(status, error_message);
        };

        const user_json = try std.fmt.allocPrint(self.allocator, "{{\"success\":true,\"data\":{{\"id\":{},\"name\":\"{s}\",\"email\":\"{s}\",\"age\":{},\"created_at\":{}}}}}", .{ user.id, user.name, user.email, user.age, user.created_at });
        defer self.allocator.free(user_json);
        return try self.createResponse("201 Created", "application/json", user_json);
    }

    fn handleUpdateUser(self: *Self, user_id: u32, body: []const u8) ![]const u8 {
        if (body.len == 0) {
            return try self.createErrorResponse("400 Bad Request", "Request body is required");
        }

        const UpdateUserRequest = @import("user.zig").UpdateUserRequest;
        const parsed = std.json.parseFromSlice(UpdateUserRequest, self.allocator, body, .{}) catch {
            return try self.createErrorResponse("400 Bad Request", "Invalid JSON format");
        };
        defer parsed.deinit();

        const updated_user = self.storage.updateUser(user_id, parsed.value) catch |err| {
            const error_message = switch (err) {
                error.EmailAlreadyExists => "Email already exists",
                error.InvalidName => "Invalid name provided",
                error.InvalidEmail => "Invalid email provided",
                error.InvalidEmailFormat => "Invalid email format",
                error.InvalidAge => "Invalid age provided",
                else => "Failed to update user",
            };
            const status = switch (err) {
                error.EmailAlreadyExists => "409 Conflict",
                error.InvalidName, error.InvalidEmail, error.InvalidEmailFormat, error.InvalidAge => "422 Unprocessable Entity",
                else => "500 Internal Server Error",
            };
            return try self.createErrorResponse(status, error_message);
        } orelse {
            return try self.createErrorResponse("404 Not Found", "User not found");
        };

        const user_json = try std.fmt.allocPrint(self.allocator, "{{\"success\":true,\"data\":{{\"id\":{},\"name\":\"{s}\",\"email\":\"{s}\",\"age\":{},\"created_at\":{}}}}}", .{ updated_user.id, updated_user.name, updated_user.email, updated_user.age, updated_user.created_at });
        defer self.allocator.free(user_json);
        return try self.createResponse("200 OK", "application/json", user_json);
    }

    fn handleDeleteUser(self: *Self, user_id: u32) ![]const u8 {
        const deleted = self.storage.deleteUser(user_id) catch {
            return try self.createErrorResponse("500 Internal Server Error", "Failed to delete user");
        };

        if (!deleted) {
            return try self.createErrorResponse("404 Not Found", "User not found");
        }

        return try self.createResponse("204 No Content", "application/json", "");
    }

    fn createResponse(self: *Self, status: []const u8, content_type: []const u8, body: []const u8) ![]const u8 {
        const response = try std.fmt.allocPrint(self.allocator, "HTTP/1.1 {s}\r\n" ++
            "Content-Type: {s}\r\n" ++
            "Content-Length: {}\r\n" ++
            "Access-Control-Allow-Origin: *\r\n" ++
            "Access-Control-Allow-Methods: GET, POST, PUT, DELETE, OPTIONS\r\n" ++
            "Access-Control-Allow-Headers: Content-Type\r\n" ++
            "\r\n" ++
            "{s}", .{ status, content_type, body.len, body });
        return response;
    }

    fn createErrorResponse(self: *Self, status: []const u8, message: []const u8) ![]const u8 {
        const error_json = try std.fmt.allocPrint(self.allocator, "{{\"success\":false,\"error\":\"{s}}}", .{message});
        defer self.allocator.free(error_json);
        return try self.createResponse(status, "application/json", error_json);
    }

    pub fn seedData(self: *Self) !void {
        const CreateUserRequest = @import("user.zig").CreateUserRequest;

        const sample_users = [_]CreateUserRequest{
            .{ .name = "Alice Johnson", .email = "alice@example.com", .age = 28 },
            .{ .name = "Bob Smith", .email = "bob@example.com", .age = 35 },
            .{ .name = "Carol Davis", .email = "carol@example.com", .age = 42 },
            .{ .name = "David Wilson", .email = "david@example.com", .age = 31 },
            .{ .name = "Eva Brown", .email = "eva@example.com", .age = 26 },
        };

        std.debug.print("🌱 Seeding database with sample users...\n", .{});

        for (sample_users) |user_request| {
            _ = self.storage.createUser(user_request) catch |err| {
                std.debug.print("Failed to create user {s}: {}\n", .{ user_request.name, err });
            };
        }

        const user_count = self.storage.getUserCount();
        std.debug.print("✅ Database seeded with {} users\n", .{user_count});
    }

    pub fn gracefulShutdown(self: *Self) void {
        std.debug.print("\n🛑 Shutting down server...\n", .{});
        self.deinit();
        std.debug.print("✅ Server shutdown complete\n", .{});
    }
};

test "server initialization" {
    const allocator = std.testing.allocator;

    var server = Server.init(allocator, "127.0.0.1", 8080) catch return;
    defer server.deinit();

    try std.testing.expect(server.address.getPort() == 8080);
}

test "server seeding" {
    const allocator = std.testing.allocator;

    var server = Server.init(allocator, "127.0.0.1", 8080) catch return;
    defer server.deinit();

    try server.seedData();

    const user_count = server.storage.getUserCount();
    try std.testing.expect(user_count == 5);
}
