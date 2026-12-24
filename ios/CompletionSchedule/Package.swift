// swift-tools-version:5.9
// Test-only package: Runner compiles the same file (symlinked) via Xcode.
import PackageDescription

let package = Package(
  name: "CompletionSchedule",
  targets: [
    .target(name: "CompletionSchedule"),
    .testTarget(name: "CompletionScheduleTests", dependencies: ["CompletionSchedule"]),
  ])
