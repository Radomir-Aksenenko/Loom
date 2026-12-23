import Foundation

struct LoomBusyAnnouncement: Equatable {
    var active = false
    var spoken = false
    var generation = 0
    var seenGeneration = 0

    mutating func beginTransition(busy: Bool) -> Int? {
        guard busy != active else { return nil }
        active = busy
        generation &+= 1
        if busy {
            spoken = false
            return generation
        }
        return nil
    }

    mutating func markSpoken(generation expected: Int) -> Bool {
        guard generation == expected, active else { return false }
        spoken = true
        return true
    }

    mutating func finishIfSpoken(hasAttachedSheet: Bool, isKeyWindow: Bool) -> Bool {
        guard !active, spoken else { return false }
        spoken = false
        guard !hasAttachedSheet, isKeyWindow else { return false }
        return true
    }
}

struct LoomSpinnerCounter: Equatable {
    private(set) var holders = 0

    var isActive: Bool { holders > 0 }

    mutating func acquire() -> Bool {
        holders += 1
        return holders == 1
    }

    mutating func release() -> Bool {
        guard holders > 0 else { return false }
        holders -= 1
        return holders == 0
    }
}
