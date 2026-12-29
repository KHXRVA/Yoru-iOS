load("@build_bazel_rules_swift//swift:swift.bzl", "swift_library")

swift_library(
    name = "YoruSettings",
    module_name = "YoruSettings",
    srcs = glob([
        "Sources/**/*.swift",
    ]),
    copts = [
        "-warnings-as-errors",
    ],
    deps = [
        "//Swiftgram/SGAppGroupIdentifier:SGAppGroupIdentifier",
    ],
    visibility = [
        "//visibility:public",
    ],
)
