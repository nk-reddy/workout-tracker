import Foundation

func registerUnitConverterTests(_ runner: TestRunner) {
    let suite = "UnitConverter"
    let exactFactor = 2.2046226218

    runner.register(suite: suite, "exact kg to lb factor") {
        try assertApprox(UnitConverter.kgToLb(1.0), exactFactor, tolerance: 1e-10)
        try assertApprox(UnitConverter.kgToLb(100.0), 220.46226218, tolerance: 1e-8)
    }

    runner.register(suite: suite, "exact lb to kg factor") {
        try assertApprox(UnitConverter.lbToKg(exactFactor), 1.0, tolerance: 1e-10)
        try assertApprox(UnitConverter.lbToKg(220.46226218), 100.0, tolerance: 1e-6)
    }

    runner.register(suite: suite, "kg <-> lb round trips") {
        for kg in [0.0, 2.5, 20.0, 60.0, 100.0, 142.5, 225.0] {
            let lb = UnitConverter.kgToLb(kg)
            let back = UnitConverter.lbToKg(lb)
            try assertApprox(back, kg, tolerance: 1e-9, "round trip for \(kg) kg")
        }
        for lb in [0.0, 5.0, 45.0, 135.0, 185.0, 225.0, 315.0, 405.0] {
            let kg = UnitConverter.lbToKg(lb)
            let back = UnitConverter.kgToLb(kg)
            try assertApprox(back, lb, tolerance: 1e-9, "round trip for \(lb) lb")
        }
    }

    runner.register(suite: suite, "convert between units") {
        try assertApprox(UnitConverter.convert(100.0, from: .kg, to: .kg), 100.0)
        try assertApprox(UnitConverter.convert(100.0, from: .lb, to: .lb), 100.0)
        try assertApprox(UnitConverter.convert(100.0, from: .kg, to: .lb), 100.0 * exactFactor, tolerance: 1e-8)
        try assertApprox(UnitConverter.convert(100.0, from: .lb, to: .kg), 100.0 / exactFactor, tolerance: 1e-8)
    }

    runner.register(suite: suite, "displayWeight and storageKg round trip") {
        let storage = UnitConverter.storageKg(135.0, from: .lb)
        let displayed = UnitConverter.displayWeight(storage, in: .lb)
        try assertApprox(displayed, 135.0, tolerance: 1e-6)

        let kgStorage = UnitConverter.storageKg(82.5, from: .kg)
        try assertApprox(kgStorage, 82.5, tolerance: 1e-9)
        try assertApprox(UnitConverter.displayWeight(kgStorage, in: .kg), 82.5, tolerance: 1e-9)
    }

    runner.register(suite: suite, "roundToIncrement") {
        try assertApprox(UnitConverter.roundToIncrement(134.2, step: 5.0), 135.0)
        try assertApprox(UnitConverter.roundToIncrement(132.4, step: 5.0), 130.0)
        try assertApprox(UnitConverter.roundToIncrement(61.3, step: 2.5), 62.5)
        try assertApprox(UnitConverter.roundToIncrement(61.1, step: 2.5), 60.0)
        try assertApprox(UnitConverter.roundToIncrement(10.6, step: 1.25), 10.0)
        try assertApprox(UnitConverter.roundToIncrement(10.7, step: 1.25), 11.25)
        // Step <= 0 should not crash or produce NaN
        let safe = UnitConverter.roundToIncrement(42.0, step: 0.0)
        try assertTrue(safe.isFinite)
    }

    runner.register(suite: suite, "formatWeight with and without unit") {
        let formattedKg = UnitConverter.formatWeight(100.0, unit: .kg, includeUnit: true)
        try assertTrue(formattedKg.contains("100"), "expected 100 in '\(formattedKg)'")
        try assertTrue(formattedKg.contains("kg"), "expected kg in '\(formattedKg)'")

        let formattedKgNoUnit = UnitConverter.formatWeight(100.0, unit: .kg, includeUnit: false)
        try assertFalse(formattedKgNoUnit.contains("kg"), "did not expect kg in '\(formattedKgNoUnit)'")
        try assertTrue(formattedKgNoUnit.contains("100"))

        let formattedLb = UnitConverter.formatWeight(UnitConverter.lbToKg(185.0), unit: .lb, includeUnit: true)
        try assertTrue(formattedLb.contains("185"), "expected 185 in '\(formattedLb)'")
        try assertTrue(formattedLb.contains("lb"), "expected lb in '\(formattedLb)'")
    }

    runner.register(suite: suite, "formatVolume compact and standard") {
        let standard = UnitConverter.formatVolume(UnitConverter.lbToKg(12500.0), unit: .lb, compact: false)
        try assertTrue(standard.contains("lb"), "expected lb in '\(standard)'")
        try assertTrue(standard.contains("12") && standard.contains("500"), "expected 12,500 in '\(standard)'")

        let compact = UnitConverter.formatVolume(UnitConverter.lbToKg(12500.0), unit: .lb, compact: true)
        try assertTrue(compact.lowercased().contains("k"), "expected compact k suffix in '\(compact)'")
        try assertTrue(compact.contains("lb"), "expected lb in '\(compact)'")

        let smallCompact = UnitConverter.formatVolume(UnitConverter.lbToKg(450.0), unit: .lb, compact: true)
        try assertTrue(smallCompact.contains("450"), "expected 450 in '\(smallCompact)'")
        try assertTrue(smallCompact.contains("lb"))
    }

    runner.register(suite: suite, "formatDuration") {
        let zero = UnitConverter.formatDuration(0)
        try assertFalse(zero.isEmpty)
        let underMinute = UnitConverter.formatDuration(45)
        try assertTrue(underMinute.contains("45"), "got '\(underMinute)'")
        let minutes = UnitConverter.formatDuration(125)
        try assertTrue(minutes.contains("2") && minutes.contains("5"), "got '\(minutes)'")
        let overHour = UnitConverter.formatDuration(3725)
        try assertTrue(overHour.contains("1") && overHour.contains("2"), "got '\(overHour)'")
    }

    runner.register(suite: suite, "formatCountdown") {
        try assertEqual(UnitConverter.formatCountdown(0), "0:00")
        try assertEqual(UnitConverter.formatCountdown(5), "0:05")
        try assertEqual(UnitConverter.formatCountdown(65), "1:05")
        try assertEqual(UnitConverter.formatCountdown(90), "1:30")
        try assertEqual(UnitConverter.formatCountdown(600), "10:00")
        try assertEqual(UnitConverter.formatCountdown(-15), "0:00")
    }

    runner.register(suite: suite, "zero, negative, and NaN/Infinity edge cases") {
        try assertEqual(UnitConverter.kgToLb(0), 0)
        try assertEqual(UnitConverter.lbToKg(0), 0)
        try assertEqual(UnitConverter.kgToLb(-10), 0)
        try assertEqual(UnitConverter.lbToKg(-10), 0)
        try assertEqual(UnitConverter.kgToLb(.nan), 0)
        try assertEqual(UnitConverter.lbToKg(.nan), 0)
        try assertEqual(UnitConverter.kgToLb(.infinity), 0)
        try assertEqual(UnitConverter.lbToKg(-.infinity), 0)
        try assertEqual(UnitConverter.convert(.nan, from: .kg, to: .lb), 0)
        try assertEqual(UnitConverter.convert(-5, from: .lb, to: .kg), 0)
        try assertEqual(UnitConverter.storageKg(.nan, from: .lb), 0)
        try assertEqual(UnitConverter.displayWeight(.nan, in: .lb), 0)
        try assertEqual(UnitConverter.roundToIncrement(.nan, step: 5.0), 0)
        try assertEqual(UnitConverter.roundToIncrement(-10, step: 5.0), 0)
        let negDur = UnitConverter.formatDuration(-30)
        try assertFalse(negDur.contains("-"), "negative duration should clamp to 0: '\(negDur)'")
        let nanWeight = UnitConverter.formatWeight(.nan, unit: .lb, includeUnit: true)
        try assertTrue(nanWeight.contains("0") && !nanWeight.lowercased().contains("nan"), "got '\(nanWeight)'")
        let nanVol = UnitConverter.formatVolume(.nan, unit: .kg, compact: false)
        try assertTrue(nanVol.contains("0") && !nanVol.lowercased().contains("nan"), "got '\(nanVol)'")
    }
}
