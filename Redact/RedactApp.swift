// RedactApp.swift — @main entry point for the native Redact (隐码) app.
// On launch: request Photos access once (spec §13.12), then show ContentView.
// The UI language comes from settings (resolved inside ContentView via
// I18n.resolve); all user-visible strings go through I18n.t/tf.
import SwiftUI

@main
struct RedactApp: App {
    @State private var ready = false

    var body: some Scene {
        WindowGroup {
            Group {
                if ready {
                    ContentView()
                } else {
                    Color.clear
                }
            }
            .task {
                await Intake.requestPhotoAccess()
                ready = true
            }
        }
    }
}
