import Foundation
import SwiftSignalKit
import TelegramCore
import TelegramUIPreferences

func yoruPrepareDemoTheme(accountManager: AccountManager<TelegramAccountManagerTypes>) -> Signal<Void, NoError> {
    #if targetEnvironment(simulator)
    if yoruDemoIsDark {
        return updatePresentationThemeSettingsInteractively(accountManager: accountManager, { current in
            let night = PresentationThemeReference.builtin(.night)
            var colors = current.themeSpecificAccentColors
            colors[night.index] = PresentationThemeAccentColor(themeIndex: night.index)
            return current.withUpdatedThemeSpecificAccentColors(colors)
        })
    }
    #endif
    return .single(Void())
}
