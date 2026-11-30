//
//  Bible_TilesApp.swift
//  Bible-Tiles
//
//  Created by Joseph Yaksich on 4/10/25.
//

import SwiftUI

struct Bible_TilesApp: App {
    let persistenceController = PersistenceController.shared

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environment(\.managedObjectContext, persistenceController.container.viewContext)
        }
    }
}
