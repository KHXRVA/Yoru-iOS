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
    linkopts = [
        "-Wl,-weak_framework,AppIntents",
    ],
    deps = [
        "//Yoru/YoruSettings:YoruSettings",
    ],
    visibility = [
        "//visibility:public",
    ],
)
