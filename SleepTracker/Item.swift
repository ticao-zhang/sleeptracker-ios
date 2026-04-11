//
//  Item.swift
//  SleepTracker
//
//  Created by Ticao Zhang on 4/10/26.
//

import Foundation
import SwiftData

@Model
final class Item {
    var timestamp: Date
    
    init(timestamp: Date) {
        self.timestamp = timestamp
    }
}
