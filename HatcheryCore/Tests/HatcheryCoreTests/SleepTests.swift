import Testing
@testable import HatcheryCore

@Suite struct SleepTests {
    @Test func daytimePetsSleepAtNight() {
        #expect(Sleep.isAsleep("dumpling", stage: .kid, hour: 21) && Sleep.isAsleep("dumpling", stage: .kid, hour: 0)
                && Sleep.isAsleep("dumpling", stage: .kid, hour: 6))
        #expect(!Sleep.isAsleep("dumpling", stage: .kid, hour: 7) && !Sleep.isAsleep("dumpling", stage: .kid, hour: 20))
    }

    @Test func nocturnalPetsSleepByDay() {
        #expect(Sprites.nocturnal == ["moonmoth", "starling", "wobbly", "lotl", "lumi", "lune", "ringo", "mocha"])
        #expect(Sleep.isAsleep("moonmoth", stage: .adult, hour: 9) && Sleep.isAsleep("moonmoth", stage: .adult, hour: 16))
        #expect(!Sleep.isAsleep("moonmoth", stage: .adult, hour: 17) && !Sleep.isAsleep("moonmoth", stage: .adult, hour: 23)
                && !Sleep.isAsleep("moonmoth", stage: .adult, hour: 8))
    }

    @Test func eggsNeverSleep() {
        #expect(!Sleep.isAsleep("dumpling", stage: .egg, hour: 23))
        #expect(!Sleep.isAsleep(nil, stage: .adult, hour: 23))
    }
}
