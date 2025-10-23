//! HTTP CRUD API Library for Zig
//!
//! This library provides a complete REST API implementation with CRUD operations
//! for user management. It includes HTTP server functionality, JSON serialization,
//! in-memory storage, and proper error handling.

const std = @import("std");

// Export all public modules
pub const User = @import("user.zig").User;
pub const CreateUserRequest = @import("user.zig").CreateUserRequest;
pub const UpdateUserRequest = @import("user.zig").UpdateUserRequest;

pub const UserStorage = @import("storage.zig").UserStorage;

pub const Server = @import("server.zig").Server;

// Convenience functions for common operations
pub fn createServer(allocator: std.mem.Allocator, host: []const u8, port: u16) !Server {
    return Server.init(allocator, host, port);
}

pub fn createUserStorage(allocator: std.mem.Allocator) UserStorage {
    return UserStorage.init(allocator);
}

// Version information
pub const version = "0.1.0";

test "library exports" {
    const allocator = std.testing.allocator;

    // Test that we can create a user
    const user = User.init(1, "Test User", "test@example.com", 25);
    try user.validate();

    // Test that we can create storage
    var storage = createUserStorage(allocator);
    defer storage.deinit();

    try std.testing.expect(storage.getUserCount() == 0);
}

test "version information" {
    try std.testing.expectEqualStrings("0.1.0", version);
}
