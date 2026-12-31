load("@build_bazel_rules_swift//swift:swift.bzl", "swift_library")

swift_library(
    name = "YoruPeerMenu",
    module_name = "YoruPeerMenu",
    srcs = glob([
        "Sources/**/*.swift",
    ]),
    copts = [
        "-warnings-as-errors",
    ],
    deps = [
        "//Yoru/YoruSettings:YoruSettings",
        "//Yoru/YoruSync:YoruSync",
        "//submodules/SSignalKit/SwiftSignalKit:SwiftSignalKit",
        "//submodules/Display:Display",
        "//submodules/ContextUI:ContextUI",
        "//submodules/UndoUI:UndoUI",
        "//submodules/TelegramCore:TelegramCore",
        "//submodules/LocalizedPeerData:LocalizedPeerData",
        "//submodules/TelegramPresentationData:TelegramPresentationData",
        "//submodules/PresentationDataUtils:PresentationDataUtils",
        "//submodules/AccountContext:AccountContext",
        "//submodules/AppBundle:AppBundle",
    ],
    visibility = [
        "//visibility:public",
    ],
)
