import Foundation

let runner = TestRunner()

registerUnitConverterTests(runner)
registerRestTimerEngineTests(runner)
registerPacingEngineTests(runner)
registerAnalyticsEngineTests(runner)
registerBackupAndCSVTests(runner)
registerWorkoutPersistenceTests(runner)
registerV2RotationAndMigrationTests(runner)

let allPassed = runner.runAll()
exit(allPassed ? 0 : 1)
