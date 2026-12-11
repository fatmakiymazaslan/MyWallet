//

//  MyWalletApp.swift

//  MyWallet

//

//  Created by Fatma Kıymazaslan on 1.07.2026.

//



import SwiftUI

import SwiftData



@main

struct MyWalletApp: App {

    @UIApplicationDelegateAdaptor(WalletNotificationAppDelegate.self) private var appDelegate

    @AppStorage("appLanguage") private var appLanguage = AppLanguage.tr.rawValue

    @AppStorage("appTheme") private var appTheme = AppTheme.dark.rawValue



    var body: some Scene {

        WindowGroup {

    ContentView()

            .modelContainer(WalletStore.shared.container)

            .preferredColorScheme(appTheme == AppTheme.light.rawValue ? .light : .dark)

            .environment(

                             \.locale,

Locale(identifier: AppLanguage(rawValue: appLanguage)?.localeIdentifier ?? "tr_TR")

            )

        }

    }

}
