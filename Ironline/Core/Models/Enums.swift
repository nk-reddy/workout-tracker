import Foundation

public enum WeightUnit: String, Codable, CaseIterable, Identifiable, Sendable {
    case lb
    case kg

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .lb: return "Pounds (lb)"
        case .kg: return "Kilograms (kg)"
        }
    }

    public var symbol: String { rawValue }

    /// Standard smallest plate increment step for quick +/- buttons.
    public var defaultStep: Double {
        switch self {
        case .lb: return 5.0
        case .kg: return 2.5
        }
    }

    /// Fine increment for micro-loading / dumbbells.
    public var fineStep: Double {
        switch self {
        case .lb: return 2.5
        case .kg: return 1.25
        }
    }
}

public enum MuscleGroup: String, Codable, CaseIterable, Identifiable, Sendable {
    case chest = "Chest"
    case back = "Back"
    case shoulders = "Shoulders"
    case biceps = "Biceps"
    case triceps = "Triceps"
    case forearms = "Forearms"
    case quads = "Quads"
    case hamstrings = "Hamstrings"
    case glutes = "Glutes"
    case calves = "Calves"
    case core = "Core"
    case fullBody = "Full Body"
    case cardio = "Cardio"

    public var id: String { rawValue }

    public var shortName: String {
        switch self {
        case .hamstrings: return "Hams"
        case .shoulders: return "Delts"
        case .forearms: return "Arms"
        case .fullBody: return "Full"
        default: return rawValue
        }
    }

    public var iconName: String {
        switch self {
        case .chest: return "figure.strengthtraining.traditional"
        case .back: return "figure.rower"
        case .shoulders: return "figure.arms.open"
        case .biceps, .triceps, .forearms: return "dumbbell.fill"
        case .quads, .hamstrings, .glutes, .calves: return "figure.run"
        case .core: return "figure.core.training"
        case .fullBody: return "figure.mixed.cardio"
        case .cardio: return "heart.fill"
        }
    }
}

public enum Equipment: String, Codable, CaseIterable, Identifiable, Sendable {
    case barbell = "Barbell"
    case dumbbell = "Dumbbell"
    case cable = "Cable"
    case machine = "Machine"
    case bodyweight = "Bodyweight"
    case smithMachine = "Smith Machine"
    case kettlebell = "Kettlebell"
    case resistanceBand = "Resistance Band"
    case ezBar = "EZ Bar"
    case trapBar = "Trap Bar"
    case plateLoaded = "Plate Loaded"
    case cardioMachine = "Cardio"
    case other = "Other"

    public var id: String { rawValue }

    public var isWeightedByDefault: Bool {
        self != .bodyweight && self != .cardioMachine
    }
}

public enum Weekday: Int, Codable, CaseIterable, Identifiable, Comparable, Sendable {
    case sunday = 1
    case monday = 2
    case tuesday = 3
    case wednesday = 4
    case thursday = 5
    case friday = 6
    case saturday = 7

    public var id: Int { rawValue }

    public static func < (lhs: Weekday, rhs: Weekday) -> Bool {
        lhs.rawValue < rhs.rawValue
    }

    /// Mon-Sun display ordering for weekly scheduling UI.
    public static var mondayFirst: [Weekday] {
        [.monday, .tuesday, .wednesday, .thursday, .friday, .saturday, .sunday]
    }

    public var shortName: String {
        switch self {
        case .sunday: return "Sun"
        case .monday: return "Mon"
        case .tuesday: return "Tue"
        case .wednesday: return "Wed"
        case .thursday: return "Thu"
        case .friday: return "Fri"
        case .saturday: return "Sat"
        }
    }

    public var initial: String {
        switch self {
        case .sunday: return "S"
        case .monday: return "M"
        case .tuesday: return "T"
        case .wednesday: return "W"
        case .thursday: return "T"
        case .friday: return "F"
        case .saturday: return "S"
        }
    }

    public var fullName: String {
        switch self {
        case .sunday: return "Sunday"
        case .monday: return "Monday"
        case .tuesday: return "Tuesday"
        case .wednesday: return "Wednesday"
        case .thursday: return "Thursday"
        case .friday: return "Friday"
        case .saturday: return "Saturday"
        }
    }

    public static func from(date: Date, calendar: Calendar = .current) -> Weekday {
        let component = calendar.component(.weekday, from: date)
        return Weekday(rawValue: component) ?? .monday
    }
}

public enum SetType: String, Codable, CaseIterable, Identifiable, Sendable {
    case working = "Working"
    case warmup = "Warm-up"
    case dropSet = "Drop"
    case failure = "Failure"

    public var id: String { rawValue }

    public var badge: String? {
        switch self {
        case .working: return nil
        case .warmup: return "W"
        case .dropSet: return "D"
        case .failure: return "F"
        }
    }
}

public enum ThemeMode: String, Codable, CaseIterable, Identifiable, Sendable {
    case dark
    case light
    case system

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .dark: return "Dark"
        case .light: return "Light"
        case .system: return "System"
        }
    }
}

public enum PRType: String, Codable, CaseIterable, Identifiable, Sendable {
    case heaviestWeight = "Weight PR"
    case estimatedOneRM = "Est. 1RM PR"
    case maxReps = "Rep PR"
    case bestVolume = "Volume PR"

    public var id: String { rawValue }

    public var iconName: String {
        switch self {
        case .heaviestWeight: return "trophy.fill"
        case .estimatedOneRM: return "flame.fill"
        case .maxReps: return "repeat.circle.fill"
        case .bestVolume: return "chart.line.uptrend.xyaxis"
        }
    }
}

public enum SessionStatus: String, Codable, Sendable {
    case active
    case completed
    case discarded
}

public enum TimerStatus: String, Codable, Sendable {
    case idle
    case running
    case paused
    case finished
}
