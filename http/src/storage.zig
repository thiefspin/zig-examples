const std = @import("std");
const User = @import("user.zig").User;
const CreateUserRequest = @import("user.zig").CreateUserRequest;
const UpdateUserRequest = @import("user.zig").UpdateUserRequest;
const Allocator = std.mem.Allocator;

pub const UserStorage = struct {
    users: std.AutoHashMap(u32, User),
    next_id: u32,
    allocator: Allocator,
    mutex: std.Thread.Mutex,

    const Self = @This();

    pub fn init(allocator: Allocator) Self {
        return Self{
            .users = std.AutoHashMap(u32, User).init(allocator),
            .next_id = 1,
            .allocator = allocator,
            .mutex = std.Thread.Mutex{},
        };
    }

    pub fn deinit(self: *Self) void {
        self.mutex.lock();
        defer self.mutex.unlock();

        var iterator = self.users.iterator();
        while (iterator.next()) |entry| {
            entry.value_ptr.deinit(self.allocator);
        }
        self.users.deinit();
    }

    pub fn createUser(self: *Self, request: CreateUserRequest) !User {
        try request.validate();

        self.mutex.lock();
        defer self.mutex.unlock();

        // Check if email already exists
        var iterator = self.users.iterator();
        while (iterator.next()) |entry| {
            if (std.mem.eql(u8, entry.value_ptr.email, request.email)) {
                return error.EmailAlreadyExists;
            }
        }

        const id = self.next_id;
        self.next_id += 1;

        // Create copies of strings that will be owned by the user
        const name_copy = try self.allocator.dupe(u8, request.name);
        const email_copy = try self.allocator.dupe(u8, request.email);

        const user = User.init(id, name_copy, email_copy, request.age);
        try self.users.put(id, user);

        return user;
    }

    pub fn getUserById(self: *Self, id: u32) ?User {
        self.mutex.lock();
        defer self.mutex.unlock();

        return self.users.get(id);
    }

    pub fn getAllUsers(self: *Self, allocator: Allocator) ![]User {
        self.mutex.lock();
        defer self.mutex.unlock();

        const count = self.users.count();
        if (count == 0) {
            return &[_]User{};
        }

        const users_array = try allocator.alloc(User, count);
        var i: usize = 0;
        var iterator = self.users.iterator();
        while (iterator.next()) |entry| {
            users_array[i] = entry.value_ptr.*;
            i += 1;
        }

        return users_array;
    }

    pub fn updateUser(self: *Self, id: u32, request: UpdateUserRequest) !?User {
        try request.validate();

        self.mutex.lock();
        defer self.mutex.unlock();

        const user_ptr = self.users.getPtr(id) orelse return null;

        // Check if email already exists (if updating email)
        if (request.email) |new_email| {
            var iterator = self.users.iterator();
            while (iterator.next()) |entry| {
                if (entry.key_ptr.* != id and std.mem.eql(u8, entry.value_ptr.email, new_email)) {
                    return error.EmailAlreadyExists;
                }
            }
        }

        // Update fields if provided
        if (request.name) |new_name| {
            self.allocator.free(user_ptr.name);
            user_ptr.name = try self.allocator.dupe(u8, new_name);
        }

        if (request.email) |new_email| {
            self.allocator.free(user_ptr.email);
            user_ptr.email = try self.allocator.dupe(u8, new_email);
        }

        if (request.age) |new_age| {
            user_ptr.age = new_age;
        }

        return user_ptr.*;
    }

    pub fn deleteUser(self: *Self, id: u32) !bool {
        self.mutex.lock();
        defer self.mutex.unlock();

        if (self.users.fetchRemove(id)) |kv| {
            kv.value.deinit(self.allocator);
            return true;
        }
        return false;
    }

    pub fn getUserCount(self: *Self) u32 {
        self.mutex.lock();
        defer self.mutex.unlock();

        return @intCast(self.users.count());
    }

    pub fn userExists(self: *Self, id: u32) bool {
        self.mutex.lock();
        defer self.mutex.unlock();

        return self.users.contains(id);
    }

    pub fn getUserByEmail(self: *Self, email: []const u8) ?User {
        self.mutex.lock();
        defer self.mutex.unlock();

        var iterator = self.users.iterator();
        while (iterator.next()) |entry| {
            if (std.mem.eql(u8, entry.value_ptr.email, email)) {
                return entry.value_ptr.*;
            }
        }
        return null;
    }
};

test "user storage operations" {
    const allocator = std.testing.allocator;
    var storage = UserStorage.init(allocator);
    defer storage.deinit();

    // Test creating a user
    const create_request = CreateUserRequest{
        .name = "John Doe",
        .email = "john@example.com",
        .age = 30,
    };

    const user = try storage.createUser(create_request);
    try std.testing.expect(user.id == 1);
    try std.testing.expectEqualStrings("John Doe", user.name);
    try std.testing.expectEqualStrings("john@example.com", user.email);
    try std.testing.expect(user.age == 30);

    // Test getting user by ID
    const retrieved_user = storage.getUserById(1);
    try std.testing.expect(retrieved_user != null);
    try std.testing.expect(retrieved_user.?.id == 1);

    // Test duplicate email
    const duplicate_request = CreateUserRequest{
        .name = "Jane Doe",
        .email = "john@example.com",
        .age = 25,
    };
    try std.testing.expectError(error.EmailAlreadyExists, storage.createUser(duplicate_request));

    // Test updating user
    const update_request = UpdateUserRequest{
        .name = "John Smith",
        .age = 31,
    };
    const updated_user = try storage.updateUser(1, update_request);
    try std.testing.expect(updated_user != null);
    try std.testing.expectEqualStrings("John Smith", updated_user.?.name);
    try std.testing.expect(updated_user.?.age == 31);

    // Test deleting user
    const deleted = try storage.deleteUser(1);
    try std.testing.expect(deleted == true);

    const deleted_user = storage.getUserById(1);
    try std.testing.expect(deleted_user == null);
}

test "user storage thread safety" {
    const allocator = std.testing.allocator;
    var storage = UserStorage.init(allocator);
    defer storage.deinit();

    // This is a basic test - in a real scenario you'd want more comprehensive
    // thread safety testing
    const count = storage.getUserCount();
    try std.testing.expect(count == 0);
}

test "user storage edge cases" {
    const allocator = std.testing.allocator;
    var storage = UserStorage.init(allocator);
    defer storage.deinit();

    // Test deleting non-existent user
    const deleted = try storage.deleteUser(999);
    try std.testing.expect(deleted == false);

    // Test getting non-existent user
    const user = storage.getUserById(999);
    try std.testing.expect(user == null);

    // Test getting user by non-existent email
    const user_by_email = storage.getUserByEmail("nonexistent@example.com");
    try std.testing.expect(user_by_email == null);

    // Test update non-existent user
    const update_request = UpdateUserRequest{
        .name = "New Name",
    };
    const updated_user = try storage.updateUser(999, update_request);
    try std.testing.expect(updated_user == null);
}

test "user storage validation errors" {
    const allocator = std.testing.allocator;
    var storage = UserStorage.init(allocator);
    defer storage.deinit();

    // Test creating user with invalid data
    const invalid_create_request = CreateUserRequest{
        .name = "",
        .email = "invalid-email",
        .age = 0,
    };
    try std.testing.expectError(error.InvalidName, storage.createUser(invalid_create_request));

    // Test creating user with invalid email format
    const invalid_email_request = CreateUserRequest{
        .name = "John Doe",
        .email = "no-at-symbol",
        .age = 30,
    };
    try std.testing.expectError(error.InvalidEmailFormat, storage.createUser(invalid_email_request));

    // Test creating user with invalid age
    const invalid_age_request = CreateUserRequest{
        .name = "John Doe",
        .email = "john@example.com",
        .age = 200,
    };
    try std.testing.expectError(error.InvalidAge, storage.createUser(invalid_age_request));
}

test "user storage getAllUsers empty and populated" {
    const allocator = std.testing.allocator;
    var storage = UserStorage.init(allocator);
    defer storage.deinit();

    // Test empty storage
    const empty_users = try storage.getAllUsers(allocator);
    defer allocator.free(empty_users);
    try std.testing.expect(empty_users.len == 0);

    // Add some users
    const request1 = CreateUserRequest{
        .name = "User 1",
        .email = "user1@example.com",
        .age = 25,
    };
    const request2 = CreateUserRequest{
        .name = "User 2",
        .email = "user2@example.com",
        .age = 30,
    };

    _ = try storage.createUser(request1);
    _ = try storage.createUser(request2);

    // Test populated storage
    const users = try storage.getAllUsers(allocator);
    defer allocator.free(users);
    try std.testing.expect(users.len == 2);
}
