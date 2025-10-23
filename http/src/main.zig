const std = @import("std");
const Server = @import("server.zig").Server;

pub fn main() !void {
    var gpa = std.heap.GeneralPurposeAllocator(.{}){};
    defer _ = gpa.deinit();
    const allocator = gpa.allocator();

    // Parse command line arguments
    var args = try std.process.argsWithAllocator(allocator);
    defer args.deinit();

    var host: []const u8 = "127.0.0.1";
    var port: u16 = 8080;
    var seed_data = false;

    // Skip program name
    _ = args.next();

    while (args.next()) |arg| {
        if (std.mem.eql(u8, arg, "--help") or std.mem.eql(u8, arg, "-h")) {
            printUsage();
            return;
        } else if (std.mem.eql(u8, arg, "--seed")) {
            seed_data = true;
        } else if (std.mem.startsWith(u8, arg, "--host=")) {
            host = arg[7..];
        } else if (std.mem.startsWith(u8, arg, "--port=")) {
            port = std.fmt.parseInt(u16, arg[7..], 10) catch {
                std.debug.print("Error: Invalid port number\n", .{});
                return;
            };
        } else {
            std.debug.print("Error: Unknown argument '{s}'\n", .{arg});
            printUsage();
            return;
        }
    }

    // Initialize server
    var server = Server.init(allocator, host, port) catch |err| {
        std.debug.print("Failed to initialize server: {}\n", .{err});
        return;
    };
    defer server.deinit();

    // Seed sample data if requested
    if (seed_data) {
        try server.seedData();
    }

    // Start the server
    server.start() catch |err| {
        std.debug.print("Server failed to start: {}\n", .{err});
        return;
    };
}

fn printUsage() void {
    std.debug.print("Zig HTTP CRUD API Server\n\n", .{});
    std.debug.print("Usage: http [options]\n\n", .{});
    std.debug.print("Options:\n", .{});
    std.debug.print("  --host=HOST    Set the host address (default: 127.0.0.1)\n", .{});
    std.debug.print("  --port=PORT    Set the port number (default: 8080)\n", .{});
    std.debug.print("  --seed         Seed the database with sample users\n", .{});
    std.debug.print("  -h, --help     Show this help message\n\n", .{});
    std.debug.print("Examples:\n", .{});
    std.debug.print("  http                          # Start server on 127.0.0.1:8080\n", .{});
    std.debug.print("  http --port=3000              # Start server on port 3000\n", .{});
    std.debug.print("  http --host=0.0.0.0 --seed    # Start on all interfaces with sample data\n\n", .{});
    std.debug.print("API Endpoints:\n", .{});
    std.debug.print("  GET    /health        - Health check and server status\n", .{});
    std.debug.print("  GET    /users         - Get all users\n", .{});
    std.debug.print("  POST   /users         - Create a new user\n", .{});
    std.debug.print("  GET    /users/:id     - Get user by ID\n", .{});
    std.debug.print("  PUT    /users/:id     - Update user by ID\n", .{});
    std.debug.print("  DELETE /users/:id     - Delete user by ID\n\n", .{});
    std.debug.print("Example API calls:\n", .{});
    std.debug.print("  curl http://localhost:8080/health\n", .{});
    std.debug.print("  curl http://localhost:8080/users\n", .{});
    std.debug.print("  curl -X POST http://localhost:8080/users \\\n", .{});
    std.debug.print("    -H \"Content-Type: application/json\" \\\n", .{});
    std.debug.print("    -d '{{\"name\":\"John Doe\",\"email\":\"john@example.com\",\"age\":30}}'\n", .{});
}

test "main function arguments parsing" {
    // This is a basic test - in a real scenario you'd want more comprehensive testing
    // of argument parsing, but that would require mocking process.args
    const allocator = std.testing.allocator;
    _ = allocator;

    // Test that the main function can be called (basic compilation test)
    // In practice, testing main functions requires more sophisticated mocking
}
