//
//  ContentView.swift
//  Bible-Tiles
//
//  Created by Joseph Yaksich on 4/10/25.
//

import SwiftUI
import CoreData

struct ContentView: View {
    @Environment(\.managedObjectContext) private var viewContext

    // FetchRequest removed as Item entity is no longer used

    var body: some View {
        NavigationView {
            // List and related UI removed as Item entity is no longer used
            Text("Content Placeholder") // Placeholder content
        }
    }

    // addItem and deleteItems functions removed as Item entity is no longer used
}

// itemFormatter removed as Item entity is no longer used

// #Preview removed or commented out as it relied on Item entity
/*
#Preview {
    ContentView().environment(\.managedObjectContext, PersistenceController.preview.container.viewContext)
}
*/
