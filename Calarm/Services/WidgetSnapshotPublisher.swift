//
//  WidgetSnapshotPublisher.swift
//  Calarm
//

import Foundation
import WidgetKit

/// Hands the Next alarm widget what it shows. Called after every reschedule; the widget is
/// reloaded only when the snapshot actually changed, since background reloads are budgeted.
enum WidgetSnapshotPublisher {
    static func publish(rings: [DepartureBoard.Ring], pausedUntil: Date?, now: Date = Date()) {
        let snapshot = NextAlarmSnapshot(
            rings: rings.map { NextAlarmSnapshot.Ring(eventID: $0.eventID, title: $0.title, fireDate: $0.fireDate) },
            pausedUntil: pausedUntil,
            accent: CalarmPersistence.string(forKey: CalarmPersistence.Key.themeAccent),
            now: now
        )
        guard NextAlarmSnapshotStore.write(snapshot) else { return }
        WidgetCenter.shared.reloadTimelines(ofKind: NextAlarmSnapshot.widgetKind)
    }
}
