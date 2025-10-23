const std = @import("std");
const json = std.json;
const Allocator = std.mem.Allocator;

pub const User = struct {
    id: u32,
    name: []const u8,
    email: []const u8,
    age: u32,
    created_at: i64,

    const Self = @This();

    pub fn init(id: u32, name: []const u8, email: []const u8, age: u32) Self {
        const now = std.time.timestamp();
        return Self{
            .id = id,
            .name = name,
            .email = email,
            .age = age,
            .created_at = now,
        };
    }

    pub fn toJson(self: Self, allocator: Allocator) ![]u8 {
        return try std.fmt.allocPrint(allocator, "{{\"id\":{},\"name\":\"{s}\",\"email\":\"{s}\",\"age\":{},\"created_at\":{}}}", .{ self.id, self.name, self.email, self.age, self.created_at });
    }

    pub fn fromJson(allocator: Allocator, json_str: []const u8) !Self {
        const parsed = try json.parseFromSlice(Self, allocator, json_str, .{});
        defer parsed.deinit();
        return parsed.value;
    }

    pub fn clone(self: Self, allocator: Allocator) !Self {
        const name_copy = try allocator.dupe(u8, self.name);
        const email_copy = try allocator.dupe(u8, self.email);

        return Self{
            .id = self.id,
            .name = name_copy,
            .email = email_copy,
            .age = self.age,
            .created_at = self.created_at,
        };
    }

    pub fn deinit(self: Self, allocator: Allocator) void {
        allocator.free(self.name);
        allocator.free(self.email);
    }

    pub fn validate(self: Self) !void {
        if (self.name.len == 0) {
            return error.InvalidName;
        }
        if (self.email.len == 0) {
            return error.InvalidEmail;
        }
        if (std.mem.indexOf(u8, self.email, "@") == null) {
            return error.InvalidEmailFormat;
        }
        if (self.age == 0 or self.age > 150) {
            return error.InvalidAge;
        }
    }
};

pub const CreateUserRequest = struct {
    name: []const u8,
    email: []const u8,
    age: u32,

    pub fn validate(self: @This()) !void {
        if (self.name.len == 0) {
            return error.InvalidName;
        }
        if (self.email.len == 0) {
            return error.InvalidEmail;
        }
        if (std.mem.indexOf(u8, self.email, "@") == null) {
            return error.InvalidEmailFormat;
        }
        if (self.age == 0 or self.age > 150) {
            return error.InvalidAge;
        }
    }
};

pub const UpdateUserRequest = struct {
    name: ?[]const u8 = null,
    email: ?[]const u8 = null,
    age: ?u32 = null,

    pub fn validate(self: @This()) !void {
        if (self.name) |name| {
            if (name.len == 0) {
                return error.InvalidName;
            }
        }
        if (self.email) |email| {
            if (email.len == 0) {
                return error.InvalidEmail;
            }
            if (std.mem.indexOf(u8, email, "@") == null) {
                return error.InvalidEmailFormat;
            }
        }
        if (self.age) |age| {
            if (age == 0 or age > 150) {
                return error.InvalidAge;
            }
        }
    }
};

test "user creation and validation" {
    const user = User.init(1, "John Doe", "john@example.com", 30);
    try user.validate();

    // Test invalid user
    const invalid_user = User.init(2, "", "invalid-email", 200);
    try std.testing.expectError(error.InvalidName, invalid_user.validate());
}

test "user JSON serialization" {
    const allocator = std.testing.allocator;

    const user = User.init(1, "John Doe", "john@example.com", 30);
    const user_json = try user.toJson(allocator);
    defer allocator.free(user_json);

    // Verify JSON contains expected fields
    try std.testing.expect(std.mem.indexOf(u8, user_json, "John Doe") != null);
    try std.testing.expect(std.mem.indexOf(u8, user_json, "john@example.com") != null);
}

test "user validation edge cases" {
    // Test user with age exactly at boundaries
    const valid_min_age_user = User.init(1, "Young User", "young@example.com", 1);
    try valid_min_age_user.validate();

    const valid_max_age_user = User.init(2, "Old User", "old@example.com", 150);
    try valid_max_age_user.validate();

    // Test user with zero age (invalid)
    const zero_age_user = User.init(3, "Zero Age", "zero@example.com", 0);
    try std.testing.expectError(error.InvalidAge, zero_age_user.validate());

    // Test user with age over limit (invalid)
    const over_age_user = User.init(4, "Over Age", "over@example.com", 151);
    try std.testing.expectError(error.InvalidAge, over_age_user.validate());
}

test "create user request validation" {
    // Test valid create request
    const valid_request = CreateUserRequest{
        .name = "Valid User",
        .email = "valid@example.com",
        .age = 25,
    };
    try valid_request.validate();

    // Test invalid name
    const invalid_name_request = CreateUserRequest{
        .name = "",
        .email = "test@example.com",
        .age = 25,
    };
    try std.testing.expectError(error.InvalidName, invalid_name_request.validate());

    // Test invalid email
    const invalid_email_request = CreateUserRequest{
        .name = "Test User",
        .email = "",
        .age = 25,
    };
    try std.testing.expectError(error.InvalidEmail, invalid_email_request.validate());

    // Test invalid email format
    const invalid_format_request = CreateUserRequest{
        .name = "Test User",
        .email = "invalid-email",
        .age = 25,
    };
    try std.testing.expectError(error.InvalidEmailFormat, invalid_format_request.validate());
}

test "update user request validation" {
    // Test valid update request with all fields
    const valid_full_request = UpdateUserRequest{
        .name = "Updated Name",
        .email = "updated@example.com",
        .age = 30,
    };
    try valid_full_request.validate();

    // Test valid update request with partial fields
    const valid_partial_request = UpdateUserRequest{
        .name = "Updated Name",
        .age = 30,
    };
    try valid_partial_request.validate();

    // Test valid update request with only email
    const valid_email_request = UpdateUserRequest{
        .email = "newemail@example.com",
    };
    try valid_email_request.validate();

    // Test empty update request (should be valid)
    const empty_request = UpdateUserRequest{};
    try empty_request.validate();

    // Test invalid name in update
    const invalid_name_update = UpdateUserRequest{
        .name = "",
    };
    try std.testing.expectError(error.InvalidName, invalid_name_update.validate());

    // Test invalid email format in update
    const invalid_email_update = UpdateUserRequest{
        .email = "invalid-format",
    };
    try std.testing.expectError(error.InvalidEmailFormat, invalid_email_update.validate());

    // Test invalid age in update
    const invalid_age_update = UpdateUserRequest{
        .age = 0,
    };
    try std.testing.expectError(error.InvalidAge, invalid_age_update.validate());
}

test "user memory management" {
    const allocator = std.testing.allocator;

    const original_user = User.init(1, "Original", "original@example.com", 25);

    // Test cloning user
    const cloned_user = try original_user.clone(allocator);
    defer cloned_user.deinit(allocator);

    // Verify clone has same data but different memory
    try std.testing.expect(cloned_user.id == original_user.id);
    try std.testing.expectEqualStrings(cloned_user.name, original_user.name);
    try std.testing.expectEqualStrings(cloned_user.email, original_user.email);
    try std.testing.expect(cloned_user.age == original_user.age);
    try std.testing.expect(cloned_user.created_at == original_user.created_at);

    // Verify they have different memory addresses
    try std.testing.expect(cloned_user.name.ptr != original_user.name.ptr);
    try std.testing.expect(cloned_user.email.ptr != original_user.email.ptr);
}
