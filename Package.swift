// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "MacCare",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .executable(name: "MacCare", targets: ["MacCare"])
    ],
    targets: [
        .executableTarget(
            name: "MacCare",
            path: "Sources/MacCare",
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("SwiftUI"),
                .linkedFramework("IOKit"),
                .linkedFramework("CryptoKit"),
                .linkedFramework("ServiceManagement"),
                .linkedFramework("UserNotifications")
            ]
        )
    ]
)
