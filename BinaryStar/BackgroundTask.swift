//
//  BackgroundTask.swift
//  BinaryStar
//

import UIKit

/// Asks iOS not to suspend the app until some work is done.
///
/// It ends itself if the time runs out, because iOS kills an app that doesn't.
final class BackgroundTask {
    private var id = UIBackgroundTaskIdentifier.invalid

    init(name: String) {
        id = UIApplication.shared.beginBackgroundTask(withName: name) { self.end() }
    }

    /// Does nothing if it has already ended.
    func end() {
        guard id != .invalid else { return }
        let endingID = id
        id = .invalid
        UIApplication.shared.endBackgroundTask(endingID)
    }
}
