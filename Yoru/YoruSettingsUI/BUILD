load("@build_bazel_rules_swift//swift:swift.bzl", "swift_library")

filegroup(
    name = "YoruUIAssets",
    srcs = glob(["Images.xcassets/**"]),
    visibility = ["//visibility:public"],
)

swift_library(
    name = "YoruSettingsUI",
    module_name = "YoruSettingsUI",
    srcs = glob([
        "Sources/**/*.swift",
    ]),
    copts = [
        "-warnings-as-errors",
    ],
    deps = [
        "//Yoru/YoruSettings:YoruSettings",
        "//Yoru/YoruPeerMenu:YoruPeerMenu",
        "//Yoru/YoruPlugins:YoruPlugins",
        "//Yoru/YoruSync:YoruSync",
        "//submodules/LegacyMediaPickerUI:LegacyMediaPickerUI",
        "//submodules/QrCodeUI:QrCodeUI",
        "//submodules/TelegramUI/Components/PeerAllowedReactionsScreen:PeerAllowedReactionsScreen",
        "//Swiftgram/SGItemListUI:SGItemListUI",
        "//Swiftgram/SGSimpleSettings:SGSimpleSettings",
        "//Swiftgram/SGStrings:SGStrings",
        "//submodules/TelegramUIPreferences:TelegramUIPreferences",
        "//submodules/UndoUI:UndoUI",
        "//submodules/TelegramUI/Components/Settings/SpeechToTextSettingsScreen",
        "//submodules/TelegramUI/Components/Chat/ChatInputDictation",
        "//submodules/TelegramUI/Components/News/NewsFeedSupport",
        "//submodules/SSignalKit/SwiftSignalKit:SwiftSignalKit",
        "//submodules/Display:Display",
        "//submodules/ContextUI:ContextUI",
        "//submodules/TelegramCore:TelegramCore",
        "//submodules/TelegramPresentationData:TelegramPresentationData",
        "//submodules/TelegramStringFormatting:TelegramStringFormatting",
        "//submodules/TextFormat:TextFormat",
        "//submodules/ItemListUI:ItemListUI",
        "//submodules/PresentationDataUtils:PresentationDataUtils",
        "//submodules/AccountContext:AccountContext",
        "//submodules/AppBundle:AppBundle",
        "//submodules/LocalizedPeerData:LocalizedPeerData",
    ],
    visibility = [
        "//visibility:public",
    ],
)
