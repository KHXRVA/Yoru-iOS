load("@build_bazel_rules_swift//swift:swift.bzl", "swift_library")

swift_library(
    name = "YoruFocus",
    module_name = "YoruFocus",
    srcs = glob([
        "Sources/**/*.swift",
    ]),
    copts = [
        "-warnings-as-errors",
    ],
    deps = [
        "//Yoru/YoruSettings:YoruSettings",
    ],
    visibility = [
        "//visibility:public",
    ],
)
