import Foundation

/// Shared configuration for the app and the share extension.
public enum AppConfig {
    /// App Group shared by the app and the share extension.
    /// Must match `com.apple.security.application-groups` in both .entitlements files
    /// (driven by APP_GROUP_ID in project.yml).
    public static let appGroupID = "group.com.vivianwang.commonplace"

    /// Custom URL scheme registered on the app target.
    public static let urlScheme = "commonplace"
}
