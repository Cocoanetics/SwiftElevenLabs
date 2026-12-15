// swift-tools-version:6.1
import PackageDescription

let package = Package(
	name: "SwiftElevenLabs",
	// macOS 13 / iOS 16 for `URL(filePath:)` and `Task.sleep(for:)`; the async
	// URLSession API the client is built on needs macOS 12 / iOS 15 anyway.
	platforms: [
		.macOS(.v13),
		.iOS(.v16),
		.tvOS(.v16),
		.watchOS(.v9),
		.visionOS(.v1)
	],
	products: [
		.library(name: "ElevenLabs", targets: ["ElevenLabs"]),
		.executable(name: "elevenlabs", targets: ["ElevenLabsCLI"])
	],
	dependencies: [
		// Only the CLI uses ArgumentParser; the library has no dependencies
		// beyond Foundation (FoundationNetworking on Linux).
		.package(url: "https://github.com/apple/swift-argument-parser", from: "1.5.0")
	],
	targets: [
		.target(
			name: "ElevenLabs",
			path: "Sources/ElevenLabs"
		),
		.executableTarget(
			name: "ElevenLabsCLI",
			dependencies: [
				"ElevenLabs",
				.product(name: "ArgumentParser", package: "swift-argument-parser")
			],
			path: "Sources/ElevenLabsCLI",
			plugins: [
				.plugin(name: "VersionGeneratorPlugin")
			]
		),
		.plugin(
			name: "VersionGeneratorPlugin",
			capability: .buildTool()
		),
		.testTarget(
			name: "ElevenLabsTests",
			dependencies: ["ElevenLabs"],
			path: "Tests/ElevenLabsTests"
		)
	]
)
