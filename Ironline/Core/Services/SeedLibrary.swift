import Foundation
import SwiftData

public struct SeedExerciseDefinition: Sendable, Hashable, Identifiable {
    public var id: UUID
    public var name: String
    public var muscleGroup: MuscleGroup
    public var secondaryMuscles: [MuscleGroup]
    public var equipment: Equipment
    public var instructions: String
    public var defaultRestSeconds: Int

    public init(
        id: UUID,
        name: String,
        muscleGroup: MuscleGroup,
        secondaryMuscles: [MuscleGroup] = [],
        equipment: Equipment,
        instructions: String,
        defaultRestSeconds: Int = 90
    ) {
        self.id = id
        self.name = name
        self.muscleGroup = muscleGroup
        self.secondaryMuscles = secondaryMuscles
        self.equipment = equipment
        self.instructions = instructions
        self.defaultRestSeconds = defaultRestSeconds
    }
}

public enum SeedLibrary {
    private static func seedID(_ code: Int) -> UUID {
        let hex = String(format: "10000000-0000-4000-8000-%012d", code)
        return UUID(uuidString: hex) ?? UUID()
    }

    public static func allSeedExercises() -> [SeedExerciseDefinition] {
        [
            // MARK: - Chest (12)
            SeedExerciseDefinition(
                id: seedID(1),
                name: "Barbell Bench Press",
                muscleGroup: .chest,
                secondaryMuscles: [.triceps, .shoulders],
                equipment: .barbell,
                instructions: "Plant feet firmly, retract shoulder blades, lower bar with control to mid-chest, and press upward without flaring elbows excessively.",
                defaultRestSeconds: 150
            ),
            SeedExerciseDefinition(
                id: seedID(2),
                name: "Incline Barbell Bench Press",
                muscleGroup: .chest,
                secondaryMuscles: [.shoulders, .triceps],
                equipment: .barbell,
                instructions: "Set bench to 30 degrees. Lower the bar to upper chest and press smoothly to lockout.",
                defaultRestSeconds: 120
            ),
            SeedExerciseDefinition(
                id: seedID(3),
                name: "Decline Barbell Bench Press",
                muscleGroup: .chest,
                secondaryMuscles: [.triceps, .shoulders],
                equipment: .barbell,
                instructions: "Lock legs securely on a slight decline bench. Lower bar to lower chest and drive straight up.",
                defaultRestSeconds: 120
            ),
            SeedExerciseDefinition(
                id: seedID(4),
                name: "Dumbbell Bench Press",
                muscleGroup: .chest,
                secondaryMuscles: [.triceps, .shoulders],
                equipment: .dumbbell,
                instructions: "Press dumbbells from chest level upward in a slight arc while keeping wrists stacked over elbows.",
                defaultRestSeconds: 90
            ),
            SeedExerciseDefinition(
                id: seedID(5),
                name: "Incline Dumbbell Press",
                muscleGroup: .chest,
                secondaryMuscles: [.shoulders, .triceps],
                equipment: .dumbbell,
                instructions: "On a 30-degree incline bench, lower dumbbells deep beside upper chest and press back together smoothly.",
                defaultRestSeconds: 90
            ),
            SeedExerciseDefinition(
                id: seedID(6),
                name: "Dumbbell Chest Fly",
                muscleGroup: .chest,
                secondaryMuscles: [.shoulders],
                equipment: .dumbbell,
                instructions: "Maintain a soft bend in the elbows. Open arms wide until a comfortable stretch is felt, then squeeze back up.",
                defaultRestSeconds: 60
            ),
            SeedExerciseDefinition(
                id: seedID(7),
                name: "Cable Chest Fly",
                muscleGroup: .chest,
                secondaryMuscles: [.shoulders],
                equipment: .cable,
                instructions: "Step forward into a staggered stance and bring handles together in front of your sternum with controlled tempo.",
                defaultRestSeconds: 60
            ),
            SeedExerciseDefinition(
                id: seedID(8),
                name: "Low-to-High Cable Fly",
                muscleGroup: .chest,
                secondaryMuscles: [.shoulders],
                equipment: .cable,
                instructions: "Pull cables upward and inward from hip height to eye level, focusing on upper chest contraction.",
                defaultRestSeconds: 60
            ),
            SeedExerciseDefinition(
                id: seedID(9),
                name: "Machine Chest Press",
                muscleGroup: .chest,
                secondaryMuscles: [.triceps, .shoulders],
                equipment: .machine,
                instructions: "Adjust seat so handles align with mid-chest. Press forward evenly and return slowly without slamming the stack.",
                defaultRestSeconds: 90
            ),
            SeedExerciseDefinition(
                id: seedID(10),
                name: "Pec Deck Machine",
                muscleGroup: .chest,
                secondaryMuscles: [.shoulders],
                equipment: .machine,
                instructions: "Keep shoulders down and elbows slightly bent. Squeeze pads together and hold briefly at peak contraction.",
                defaultRestSeconds: 60
            ),
            SeedExerciseDefinition(
                id: seedID(11),
                name: "Smith Machine Incline Press",
                muscleGroup: .chest,
                secondaryMuscles: [.shoulders, .triceps],
                equipment: .smithMachine,
                instructions: "Align upper chest under the bar on a low incline bench. Control the descent and press to near lockout.",
                defaultRestSeconds: 90
            ),
            SeedExerciseDefinition(
                id: seedID(12),
                name: "Push-Up",
                muscleGroup: .chest,
                secondaryMuscles: [.triceps, .shoulders, .core],
                equipment: .bodyweight,
                instructions: "Brace core into a rigid plank, lower chest close to the floor, and push away strongly through palms.",
                defaultRestSeconds: 60
            ),

            // MARK: - Back (13)
            SeedExerciseDefinition(
                id: seedID(13),
                name: "Conventional Deadlift",
                muscleGroup: .back,
                secondaryMuscles: [.hamstrings, .glutes, .forearms, .core],
                equipment: .barbell,
                instructions: "Keep bar over mid-foot, hinge with neutral spine, brace hard, and push the floor away while pulling bar along legs.",
                defaultRestSeconds: 180
            ),
            SeedExerciseDefinition(
                id: seedID(14),
                name: "Barbell Bent-Over Row",
                muscleGroup: .back,
                secondaryMuscles: [.biceps, .forearms, .core],
                equipment: .barbell,
                instructions: "Hinge to roughly 45 degrees with flat back. Row bar toward lower ribs and lower under control.",
                defaultRestSeconds: 120
            ),
            SeedExerciseDefinition(
                id: seedID(15),
                name: "Pendlay Row",
                muscleGroup: .back,
                secondaryMuscles: [.biceps, .hamstrings, .core],
                equipment: .barbell,
                instructions: "With torso nearly parallel to the floor, pull explosively from dead stop to lower chest and reset each rep.",
                defaultRestSeconds: 120
            ),
            SeedExerciseDefinition(
                id: seedID(16),
                name: "Pull-Up",
                muscleGroup: .back,
                secondaryMuscles: [.biceps, .forearms, .core],
                equipment: .bodyweight,
                instructions: "Start from a full hang, depress shoulder blades, pull chest toward the bar, and descend with control.",
                defaultRestSeconds: 120
            ),
            SeedExerciseDefinition(
                id: seedID(17),
                name: "Chin-Up",
                muscleGroup: .back,
                secondaryMuscles: [.biceps, .forearms],
                equipment: .bodyweight,
                instructions: "Use a shoulder-width underhand grip. Drive elbows down and back until chin clears the bar.",
                defaultRestSeconds: 120
            ),
            SeedExerciseDefinition(
                id: seedID(18),
                name: "Lat Pulldown",
                muscleGroup: .back,
                secondaryMuscles: [.biceps, .forearms],
                equipment: .cable,
                instructions: "Secure thighs under pads. Pull bar smoothly to upper chest while leaning back slightly and squeezing lats.",
                defaultRestSeconds: 90
            ),
            SeedExerciseDefinition(
                id: seedID(19),
                name: "Seated Cable Row",
                muscleGroup: .back,
                secondaryMuscles: [.biceps, .forearms],
                equipment: .cable,
                instructions: "Sit tall with slight knee bend. Drive elbows back past your torso and pause before letting shoulders protract cleanly.",
                defaultRestSeconds: 90
            ),
            SeedExerciseDefinition(
                id: seedID(20),
                name: "Single-Arm Dumbbell Row",
                muscleGroup: .back,
                secondaryMuscles: [.biceps, .forearms, .core],
                equipment: .dumbbell,
                instructions: "Brace one hand on a bench, keep spine neutral, and row the dumbbell toward your hip pocket.",
                defaultRestSeconds: 90
            ),
            SeedExerciseDefinition(
                id: seedID(21),
                name: "Chest-Supported Dumbbell Row",
                muscleGroup: .back,
                secondaryMuscles: [.biceps, .shoulders],
                equipment: .dumbbell,
                instructions: "Lie face down on an incline bench to eliminate momentum and row dumbbells cleanly while squeezing shoulder blades.",
                defaultRestSeconds: 90
            ),
            SeedExerciseDefinition(
                id: seedID(22),
                name: "T-Bar Row",
                muscleGroup: .back,
                secondaryMuscles: [.biceps, .forearms, .core],
                equipment: .plateLoaded,
                instructions: "Keep chest proud and hinge firmly. Pull handles toward lower torso while controlling the stretch at the bottom.",
                defaultRestSeconds: 120
            ),
            SeedExerciseDefinition(
                id: seedID(23),
                name: "Straight-Arm Cable Pulldown",
                muscleGroup: .back,
                secondaryMuscles: [.triceps, .core],
                equipment: .cable,
                instructions: "With nearly straight arms, sweep the bar from eye level down to your thighs focusing purely on lats.",
                defaultRestSeconds: 60
            ),
            SeedExerciseDefinition(
                id: seedID(24),
                name: "Assisted Pull-Up Machine",
                muscleGroup: .back,
                secondaryMuscles: [.biceps],
                equipment: .machine,
                instructions: "Use only enough counterweight for strict full-range reps. Pause briefly at top and bottom.",
                defaultRestSeconds: 90
            ),
            SeedExerciseDefinition(
                id: seedID(25),
                name: "Trap Bar Deadlift",
                muscleGroup: .back,
                secondaryMuscles: [.quads, .glutes, .hamstrings, .forearms],
                equipment: .trapBar,
                instructions: "Stand centered inside the hex bar, keep torso upright, brace core, and drive straight up to full hip extension.",
                defaultRestSeconds: 180
            ),

            // MARK: - Shoulders (10)
            SeedExerciseDefinition(
                id: seedID(26),
                name: "Overhead Barbell Press",
                muscleGroup: .shoulders,
                secondaryMuscles: [.triceps, .core],
                equipment: .barbell,
                instructions: "Squeeze glutes and core, press bar straight overhead moving head slightly forward once bar clears forehead.",
                defaultRestSeconds: 120
            ),
            SeedExerciseDefinition(
                id: seedID(27),
                name: "Seated Dumbbell Shoulder Press",
                muscleGroup: .shoulders,
                secondaryMuscles: [.triceps],
                equipment: .dumbbell,
                instructions: "Keep back supported against a vertical bench. Press dumbbells overhead without arching the lower back.",
                defaultRestSeconds: 90
            ),
            SeedExerciseDefinition(
                id: seedID(28),
                name: "Arnold Press",
                muscleGroup: .shoulders,
                secondaryMuscles: [.triceps],
                equipment: .dumbbell,
                instructions: "Start palms facing you at shoulder height, rotate palms forward smoothly as you press overhead.",
                defaultRestSeconds: 90
            ),
            SeedExerciseDefinition(
                id: seedID(29),
                name: "Dumbbell Lateral Raise",
                muscleGroup: .shoulders,
                secondaryMuscles: [],
                equipment: .dumbbell,
                instructions: "Lead slightly with elbows and raise dumbbells out to shoulder height in the scapular plane without swinging.",
                defaultRestSeconds: 60
            ),
            SeedExerciseDefinition(
                id: seedID(30),
                name: "Cable Lateral Raise",
                muscleGroup: .shoulders,
                secondaryMuscles: [],
                equipment: .cable,
                instructions: "Stand perpendicular to a low pulley and sweep arm outward keeping constant tension on the side delt.",
                defaultRestSeconds: 60
            ),
            SeedExerciseDefinition(
                id: seedID(31),
                name: "Cable Face Pull",
                muscleGroup: .shoulders,
                secondaryMuscles: [.back],
                equipment: .cable,
                instructions: "Pull rope attachment toward your forehead while externally rotating forearms so thumbs point behind you.",
                defaultRestSeconds: 60
            ),
            SeedExerciseDefinition(
                id: seedID(32),
                name: "Reverse Pec Deck Fly",
                muscleGroup: .shoulders,
                secondaryMuscles: [.back],
                equipment: .machine,
                instructions: "Face the pad, keep arms nearly straight, and sweep outward squeezing rear delts cleanly.",
                defaultRestSeconds: 60
            ),
            SeedExerciseDefinition(
                id: seedID(33),
                name: "Machine Shoulder Press",
                muscleGroup: .shoulders,
                secondaryMuscles: [.triceps],
                equipment: .machine,
                instructions: "Align handles at ear height and press evenly upward keeping shoulder blades pressed against the pad.",
                defaultRestSeconds: 90
            ),
            SeedExerciseDefinition(
                id: seedID(34),
                name: "Dumbbell Front Raise",
                muscleGroup: .shoulders,
                secondaryMuscles: [.chest],
                equipment: .dumbbell,
                instructions: "Raise dumbbells straight in front of you to shoulder height while keeping torso completely still.",
                defaultRestSeconds: 60
            ),
            SeedExerciseDefinition(
                id: seedID(35),
                name: "Band Pull-Apart",
                muscleGroup: .shoulders,
                secondaryMuscles: [.back],
                equipment: .resistanceBand,
                instructions: "Hold band at shoulder height with straight arms and pull apart until it lightly touches your chest.",
                defaultRestSeconds: 45
            ),

            // MARK: - Biceps (8)
            SeedExerciseDefinition(
                id: seedID(36),
                name: "Barbell Bicep Curl",
                muscleGroup: .biceps,
                secondaryMuscles: [.forearms],
                equipment: .barbell,
                instructions: "Keep elbows tucked near sides, curl bar up smoothly without leaning back, and lower under control.",
                defaultRestSeconds: 60
            ),
            SeedExerciseDefinition(
                id: seedID(37),
                name: "EZ Bar Curl",
                muscleGroup: .biceps,
                secondaryMuscles: [.forearms],
                equipment: .ezBar,
                instructions: "Grip the angled section for wrist comfort. Curl through full range and squeeze biceps at the top.",
                defaultRestSeconds: 60
            ),
            SeedExerciseDefinition(
                id: seedID(38),
                name: "Incline Dumbbell Curl",
                muscleGroup: .biceps,
                secondaryMuscles: [.forearms],
                equipment: .dumbbell,
                instructions: "Set bench to 45-60 degrees, let arms hang vertically behind torso, and curl without bringing elbows forward.",
                defaultRestSeconds: 60
            ),
            SeedExerciseDefinition(
                id: seedID(39),
                name: "Dumbbell Hammer Curl",
                muscleGroup: .biceps,
                secondaryMuscles: [.forearms],
                equipment: .dumbbell,
                instructions: "Keep palms facing each other throughout the rep to target both biceps and brachioradialis.",
                defaultRestSeconds: 60
            ),
            SeedExerciseDefinition(
                id: seedID(40),
                name: "Preacher Curl",
                muscleGroup: .biceps,
                secondaryMuscles: [.forearms],
                equipment: .ezBar,
                instructions: "Rest upper arms snugly on the pad, lower smoothly almost to full extension, and curl up strictly.",
                defaultRestSeconds: 60
            ),
            SeedExerciseDefinition(
                id: seedID(41),
                name: "Cable Bicep Curl",
                muscleGroup: .biceps,
                secondaryMuscles: [.forearms],
                equipment: .cable,
                instructions: "Use a straight or EZ attachment on the low pulley to maintain smooth continuous tension across the entire rep.",
                defaultRestSeconds: 60
            ),
            SeedExerciseDefinition(
                id: seedID(42),
                name: "Concentration Curl",
                muscleGroup: .biceps,
                secondaryMuscles: [.forearms],
                equipment: .dumbbell,
                instructions: "Brace elbow against inner thigh while seated and curl strictly without swinging.",
                defaultRestSeconds: 60
            ),
            SeedExerciseDefinition(
                id: seedID(43),
                name: "Machine Bicep Curl",
                muscleGroup: .biceps,
                secondaryMuscles: [.forearms],
                equipment: .machine,
                instructions: "Align elbow joint with machine pivot point, squeeze through peak contraction, and lower slowly.",
                defaultRestSeconds: 60
            ),

            // MARK: - Triceps (8)
            SeedExerciseDefinition(
                id: seedID(44),
                name: "Tricep Rope Pushdown",
                muscleGroup: .triceps,
                secondaryMuscles: [],
                equipment: .cable,
                instructions: "Pin elbows at your sides, extend arms fully while spreading the rope slightly at the bottom.",
                defaultRestSeconds: 60
            ),
            SeedExerciseDefinition(
                id: seedID(45),
                name: "Straight-Bar Cable Pushdown",
                muscleGroup: .triceps,
                secondaryMuscles: [],
                equipment: .cable,
                instructions: "Stand tall with slight forward lean, press bar to full elbow extension, and control the return.",
                defaultRestSeconds: 60
            ),
            SeedExerciseDefinition(
                id: seedID(46),
                name: "Overhead Cable Tricep Extension",
                muscleGroup: .triceps,
                secondaryMuscles: [],
                equipment: .cable,
                instructions: "Face away from pulley with rope overhead. Bend elbows deeply for a long-head stretch and extend smoothly.",
                defaultRestSeconds: 60
            ),
            SeedExerciseDefinition(
                id: seedID(47),
                name: "EZ Bar Skull Crusher",
                muscleGroup: .triceps,
                secondaryMuscles: [],
                equipment: .ezBar,
                instructions: "Angle arms slightly behind vertical, lower bar calmly toward forehead/crown, and extend to lockout.",
                defaultRestSeconds: 75
            ),
            SeedExerciseDefinition(
                id: seedID(48),
                name: "Close-Grip Barbell Bench Press",
                muscleGroup: .triceps,
                secondaryMuscles: [.chest, .shoulders],
                equipment: .barbell,
                instructions: "Grip slightly inside shoulder width, keep elbows close to torso, and drive straight up.",
                defaultRestSeconds: 120
            ),
            SeedExerciseDefinition(
                id: seedID(49),
                name: "Tricep Dip",
                muscleGroup: .triceps,
                secondaryMuscles: [.chest, .shoulders],
                equipment: .bodyweight,
                instructions: "Keep torso relatively upright to bias triceps, lower to comfortable depth, and press cleanly to top.",
                defaultRestSeconds: 90
            ),
            SeedExerciseDefinition(
                id: seedID(50),
                name: "Single-Arm Dumbbell Overhead Extension",
                muscleGroup: .triceps,
                secondaryMuscles: [],
                equipment: .dumbbell,
                instructions: "Keep upper arm vertical near your ear, lower dumbbell behind your head, and press upward fully.",
                defaultRestSeconds: 60
            ),
            SeedExerciseDefinition(
                id: seedID(51),
                name: "Machine Tricep Extension",
                muscleGroup: .triceps,
                secondaryMuscles: [],
                equipment: .machine,
                instructions: "Align elbows with axis, extend fully with steady control, and stop just short of weight stack clanking.",
                defaultRestSeconds: 60
            ),

            // MARK: - Forearms (4)
            SeedExerciseDefinition(
                id: seedID(52),
                name: "Barbell Wrist Curl",
                muscleGroup: .forearms,
                secondaryMuscles: [],
                equipment: .barbell,
                instructions: "Rest forearms flat across thighs or bench with palms up. Curl wrists upward and lower slowly.",
                defaultRestSeconds: 45
            ),
            SeedExerciseDefinition(
                id: seedID(53),
                name: "Reverse EZ Bar Curl",
                muscleGroup: .forearms,
                secondaryMuscles: [.biceps],
                equipment: .ezBar,
                instructions: "Grip with palms facing down and curl cleanly while keeping elbows stable at your sides.",
                defaultRestSeconds: 60
            ),
            SeedExerciseDefinition(
                id: seedID(54),
                name: "Farmer's Carry",
                muscleGroup: .forearms,
                secondaryMuscles: [.core, .shoulders, .fullBody],
                equipment: .dumbbell,
                instructions: "Hold heavy dumbbells at your sides, stand tall with packed shoulders, and walk with steady steps.",
                defaultRestSeconds: 90
            ),
            SeedExerciseDefinition(
                id: seedID(55),
                name: "Dead Hang",
                muscleGroup: .forearms,
                secondaryMuscles: [.back],
                equipment: .bodyweight,
                instructions: "Hang securely from a pull-up bar with firm grip and relaxed breathing until target time completes.",
                defaultRestSeconds: 60
            ),

            // MARK: - Quads (9)
            SeedExerciseDefinition(
                id: seedID(56),
                name: "Barbell Back Squat",
                muscleGroup: .quads,
                secondaryMuscles: [.glutes, .hamstrings, .core],
                equipment: .barbell,
                instructions: "Brace core before descending, sit hips between knees keeping heels planted, and drive upward powerfully.",
                defaultRestSeconds: 180
            ),
            SeedExerciseDefinition(
                id: seedID(57),
                name: "Barbell Front Squat",
                muscleGroup: .quads,
                secondaryMuscles: [.glutes, .core, .back],
                equipment: .barbell,
                instructions: "Keep elbows high and torso upright in the front rack position. Squat deep and drive straight up.",
                defaultRestSeconds: 150
            ),
            SeedExerciseDefinition(
                id: seedID(58),
                name: "Leg Press",
                muscleGroup: .quads,
                secondaryMuscles: [.glutes, .hamstrings],
                equipment: .plateLoaded,
                instructions: "Place feet shoulder-width on sled, lower until knees approach deep flexion without hips lifting, and press up.",
                defaultRestSeconds: 120
            ),
            SeedExerciseDefinition(
                id: seedID(59),
                name: "Hack Squat",
                muscleGroup: .quads,
                secondaryMuscles: [.glutes],
                equipment: .plateLoaded,
                instructions: "Keep lower back flush against the pad throughout. Descend smoothly and drive through mid-foot.",
                defaultRestSeconds: 120
            ),
            SeedExerciseDefinition(
                id: seedID(60),
                name: "Leg Extension",
                muscleGroup: .quads,
                secondaryMuscles: [],
                equipment: .machine,
                instructions: "Align knee joint with machine pivot, extend legs fully, squeeze quads briefly, and lower smoothly.",
                defaultRestSeconds: 75
            ),
            SeedExerciseDefinition(
                id: seedID(61),
                name: "Bulgarian Split Squat",
                muscleGroup: .quads,
                secondaryMuscles: [.glutes, .hamstrings, .core],
                equipment: .dumbbell,
                instructions: "Elevate rear foot on a bench, lower rear knee smoothly toward floor, and drive up through front foot.",
                defaultRestSeconds: 90
            ),
            SeedExerciseDefinition(
                id: seedID(62),
                name: "Walking Dumbbell Lunge",
                muscleGroup: .quads,
                secondaryMuscles: [.glutes, .hamstrings, .core],
                equipment: .dumbbell,
                instructions: "Take controlled forward steps keeping torso tall and front knee tracking cleanly over toes.",
                defaultRestSeconds: 90
            ),
            SeedExerciseDefinition(
                id: seedID(63),
                name: "Goblet Squat",
                muscleGroup: .quads,
                secondaryMuscles: [.glutes, .core],
                equipment: .kettlebell,
                instructions: "Hold kettlebell close to sternum, keep elbows inside knees at bottom, and stand tall smoothly.",
                defaultRestSeconds: 90
            ),
            SeedExerciseDefinition(
                id: seedID(64),
                name: "Smith Machine Squat",
                muscleGroup: .quads,
                secondaryMuscles: [.glutes, .core],
                equipment: .smithMachine,
                instructions: "Position feet slightly forward of the bar, keep back tight, and descend smoothly with controlled tempo.",
                defaultRestSeconds: 120
            ),

            // MARK: - Hamstrings (6)
            SeedExerciseDefinition(
                id: seedID(65),
                name: "Romanian Deadlift",
                muscleGroup: .hamstrings,
                secondaryMuscles: [.glutes, .back, .forearms],
                equipment: .barbell,
                instructions: "Unlock knees softly, push hips straight back keeping bar close to thighs until deep hamstring stretch, then return.",
                defaultRestSeconds: 120
            ),
            SeedExerciseDefinition(
                id: seedID(66),
                name: "Dumbbell Romanian Deadlift",
                muscleGroup: .hamstrings,
                secondaryMuscles: [.glutes, .back],
                equipment: .dumbbell,
                instructions: "Slide dumbbells down front of legs while maintaining a flat neutral spine throughout the hip hinge.",
                defaultRestSeconds: 90
            ),
            SeedExerciseDefinition(
                id: seedID(67),
                name: "Lying Leg Curl",
                muscleGroup: .hamstrings,
                secondaryMuscles: [.calves],
                equipment: .machine,
                instructions: "Keep hips pressed firmly into the bench pad while curling heels smoothly toward glutes.",
                defaultRestSeconds: 75
            ),
            SeedExerciseDefinition(
                id: seedID(68),
                name: "Seated Leg Curl",
                muscleGroup: .hamstrings,
                secondaryMuscles: [.calves],
                equipment: .machine,
                instructions: "Lock thigh pad securely down, flex legs cleanly under seat, and control the eccentric stretch.",
                defaultRestSeconds: 75
            ),
            SeedExerciseDefinition(
                id: seedID(69),
                name: "Good Morning",
                muscleGroup: .hamstrings,
                secondaryMuscles: [.glutes, .back],
                equipment: .barbell,
                instructions: "With bar secured on upper back and braced core, hinge hips backward strictly until torso approaches parallel.",
                defaultRestSeconds: 120
            ),
            SeedExerciseDefinition(
                id: seedID(70),
                name: "Nordic Hamstring Curl",
                muscleGroup: .hamstrings,
                secondaryMuscles: [.glutes],
                equipment: .bodyweight,
                instructions: "Anchor ankles securely and slowly lower torso forward keeping hips extended; push back up gently as needed.",
                defaultRestSeconds: 90
            ),

            // MARK: - Glutes (5)
            SeedExerciseDefinition(
                id: seedID(71),
                name: "Barbell Hip Thrust",
                muscleGroup: .glutes,
                secondaryMuscles: [.hamstrings, .quads, .core],
                equipment: .barbell,
                instructions: "Rest upper back on bench, pad bar across hips, drive through heels to full extension with ribs tucked down.",
                defaultRestSeconds: 120
            ),
            SeedExerciseDefinition(
                id: seedID(72),
                name: "Cable Glute Kickback",
                muscleGroup: .glutes,
                secondaryMuscles: [.hamstrings],
                equipment: .cable,
                instructions: "Attach ankle strap to low pulley, keep torso stable, and sweep working leg straight back squeezing glutes.",
                defaultRestSeconds: 60
            ),
            SeedExerciseDefinition(
                id: seedID(73),
                name: "Hip Abduction Machine",
                muscleGroup: .glutes,
                secondaryMuscles: [],
                equipment: .machine,
                instructions: "Drive knees smoothly outward against pads with controlled tempo and avoid bouncing at the start.",
                defaultRestSeconds: 60
            ),
            SeedExerciseDefinition(
                id: seedID(74),
                name: "Kettlebell Swing",
                muscleGroup: .glutes,
                secondaryMuscles: [.hamstrings, .core, .back],
                equipment: .kettlebell,
                instructions: "Hinge back sharply and snap hips forward explosively to float the bell to chest height with relaxed arms.",
                defaultRestSeconds: 75
            ),
            SeedExerciseDefinition(
                id: seedID(75),
                name: "Glute Bridge",
                muscleGroup: .glutes,
                secondaryMuscles: [.hamstrings, .core],
                equipment: .bodyweight,
                instructions: "Lie on floor with knees bent, drive hips upward squeezing glutes firmly at top for one second.",
                defaultRestSeconds: 60
            ),

            // MARK: - Calves (4)
            SeedExerciseDefinition(
                id: seedID(76),
                name: "Standing Calf Raise",
                muscleGroup: .calves,
                secondaryMuscles: [],
                equipment: .machine,
                instructions: "Pause deeply in the bottom stretch, then drive smoothly onto balls of feet and squeeze at the top.",
                defaultRestSeconds: 60
            ),
            SeedExerciseDefinition(
                id: seedID(77),
                name: "Seated Calf Raise",
                muscleGroup: .calves,
                secondaryMuscles: [],
                equipment: .machine,
                instructions: "Perform slow controlled full-range reps to bias the soleus muscle beneath the gastrocnemius.",
                defaultRestSeconds: 60
            ),
            SeedExerciseDefinition(
                id: seedID(78),
                name: "Leg Press Calf Raise",
                muscleGroup: .calves,
                secondaryMuscles: [],
                equipment: .plateLoaded,
                instructions: "Place balls of feet on the bottom edge of the sled, keep knees nearly straight, and press smoothly.",
                defaultRestSeconds: 60
            ),
            SeedExerciseDefinition(
                id: seedID(79),
                name: "Single-Leg Dumbbell Calf Raise",
                muscleGroup: .calves,
                secondaryMuscles: [],
                equipment: .dumbbell,
                instructions: "Hold a dumbbell on the working side on a step edge and use free hand lightly for balance.",
                defaultRestSeconds: 45
            ),

            // MARK: - Core (7)
            SeedExerciseDefinition(
                id: seedID(80),
                name: "Cable Crunch",
                muscleGroup: .core,
                secondaryMuscles: [],
                equipment: .cable,
                instructions: "Kneel facing high pulley holding rope beside head. Curl spine downward smoothly without sitting hips back.",
                defaultRestSeconds: 60
            ),
            SeedExerciseDefinition(
                id: seedID(81),
                name: "Hanging Leg Raise",
                muscleGroup: .core,
                secondaryMuscles: [.forearms],
                equipment: .bodyweight,
                instructions: "Hang steadily and curl pelvis upward while raising legs without swinging.",
                defaultRestSeconds: 60
            ),
            SeedExerciseDefinition(
                id: seedID(82),
                name: "Ab Wheel Rollout",
                muscleGroup: .core,
                secondaryMuscles: [.shoulders, .back],
                equipment: .other,
                instructions: "Keep ribs down and glutes tucked, roll out smoothly only as far as lower back stays neutral, then pull back.",
                defaultRestSeconds: 60
            ),
            SeedExerciseDefinition(
                id: seedID(83),
                name: "Plank",
                muscleGroup: .core,
                secondaryMuscles: [.shoulders, .glutes],
                equipment: .bodyweight,
                instructions: "Elbows under shoulders, squeeze glutes and quads, hold a rigid straight line while breathing steadily.",
                defaultRestSeconds: 60
            ),
            SeedExerciseDefinition(
                id: seedID(84),
                name: "Pallof Press",
                muscleGroup: .core,
                secondaryMuscles: [.shoulders],
                equipment: .cable,
                instructions: "Stand sideways to pulley, press handle straight out from sternum resisting torso rotation.",
                defaultRestSeconds: 45
            ),
            SeedExerciseDefinition(
                id: seedID(85),
                name: "Decline Sit-Up",
                muscleGroup: .core,
                secondaryMuscles: [],
                equipment: .bodyweight,
                instructions: "Secure feet on decline bench, cross arms over chest or hold a plate, and roll up with control.",
                defaultRestSeconds: 60
            ),
            SeedExerciseDefinition(
                id: seedID(86),
                name: "Russian Twist",
                muscleGroup: .core,
                secondaryMuscles: [],
                equipment: .kettlebell,
                instructions: "Balance comfortably with braced spine and rotate torso side-to-side cleanly.",
                defaultRestSeconds: 45
            ),

            // MARK: - Full Body (5)
            SeedExerciseDefinition(
                id: seedID(87),
                name: "Power Clean",
                muscleGroup: .fullBody,
                secondaryMuscles: [.back, .quads, .glutes, .shoulders],
                equipment: .barbell,
                instructions: "Pull smoothly from floor, extend hips explosively once bar reaches upper thigh, and catch crisply in front rack.",
                defaultRestSeconds: 180
            ),
            SeedExerciseDefinition(
                id: seedID(88),
                name: "Dumbbell Thruster",
                muscleGroup: .fullBody,
                secondaryMuscles: [.quads, .shoulders, .glutes, .core],
                equipment: .dumbbell,
                instructions: "Squat deep with dumbbells at shoulders and drive smoothly overhead in one continuous athletic motion.",
                defaultRestSeconds: 120
            ),
            SeedExerciseDefinition(
                id: seedID(89),
                name: "Kettlebell Turkish Get-Up",
                muscleGroup: .fullBody,
                secondaryMuscles: [.core, .shoulders, .glutes],
                equipment: .kettlebell,
                instructions: "Keep locked arm vertical overhead and move deliberately through each floor-to-stand transition.",
                defaultRestSeconds: 90
            ),
            SeedExerciseDefinition(
                id: seedID(90),
                name: "Burpee",
                muscleGroup: .fullBody,
                secondaryMuscles: [.chest, .quads, .core, .cardio],
                equipment: .bodyweight,
                instructions: "Drop smoothly to plank/push-up, snap feet under hips, and jump up under control.",
                defaultRestSeconds: 60
            ),
            SeedExerciseDefinition(
                id: seedID(91),
                name: "Battle Ropes",
                muscleGroup: .fullBody,
                secondaryMuscles: [.shoulders, .core, .cardio],
                equipment: .other,
                instructions: "Maintain an athletic half-squat stance and create steady alternating waves keeping core braced.",
                defaultRestSeconds: 60
            ),

            // MARK: - Cardio (5)
            SeedExerciseDefinition(
                id: seedID(92),
                name: "Treadmill Run",
                muscleGroup: .cardio,
                secondaryMuscles: [.quads, .hamstrings, .calves],
                equipment: .cardioMachine,
                instructions: "Maintain relaxed posture and steady cadence at your target pace or incline.",
                defaultRestSeconds: 60
            ),
            SeedExerciseDefinition(
                id: seedID(93),
                name: "Incline Treadmill Walk",
                muscleGroup: .cardio,
                secondaryMuscles: [.glutes, .calves],
                equipment: .cardioMachine,
                instructions: "Set incline between 8-12% and walk briskly without gripping the handrails.",
                defaultRestSeconds: 60
            ),
            SeedExerciseDefinition(
                id: seedID(94),
                name: "Rowing Machine",
                muscleGroup: .cardio,
                secondaryMuscles: [.back, .quads, .core],
                equipment: .cardioMachine,
                instructions: "Drive with legs first, lean slightly, pull handle to lower ribs, then reverse smoothly.",
                defaultRestSeconds: 60
            ),
            SeedExerciseDefinition(
                id: seedID(95),
                name: "Assault Bike",
                muscleGroup: .cardio,
                secondaryMuscles: [.fullBody, .quads, .shoulders],
                equipment: .cardioMachine,
                instructions: "Push and pull evenly with arms and legs to sustain steady wattage across intervals.",
                defaultRestSeconds: 60
            ),
            SeedExerciseDefinition(
                id: seedID(96),
                name: "Stair Climber",
                muscleGroup: .cardio,
                secondaryMuscles: [.quads, .glutes, .calves],
                equipment: .cardioMachine,
                instructions: "Step tall through full foot placement without leaning heavily on rails.",
                defaultRestSeconds: 60
            )
        ]
    }

    public static func seedIfNeeded(context: ModelContext, preferences: AppPreferences) {
        guard !preferences.hasSeededInitialData else { return }

        let definitions = allSeedExercises()
        let existingExercises = (try? context.fetch(FetchDescriptor<Exercise>())) ?? []
        var exercisesByID: [UUID: Exercise] = Dictionary(
            uniqueKeysWithValues: existingExercises.map { ($0.id, $0) }
        )

        for def in definitions where exercisesByID[def.id] == nil {
            let model = Exercise(
                id: def.id,
                name: def.name,
                muscleGroup: def.muscleGroup,
                secondaryMuscles: def.secondaryMuscles,
                equipment: def.equipment,
                instructions: def.instructions,
                defaultRestSeconds: def.defaultRestSeconds,
                isCustom: false,
                isArchived: false
            )
            context.insert(model)
            exercisesByID[model.id] = model
        }

        let existingSplits = (try? context.fetch(FetchDescriptor<WorkoutSplit>())) ?? []
        if existingSplits.isEmpty {
            seedStarterSplits(context: context, exercises: Array(exercisesByID.values))
        }

        preferences.hasSeededInitialData = true
        try? context.save()
    }

    private static func seedStarterSplits(context: ModelContext, exercises: [Exercise]) {
        var lookup: [String: Exercise] = [:]
        for exercise in exercises {
            lookup[exercise.name] = exercise
        }

        func makeRoutineExercise(
            _ name: String,
            sortOrder: Int,
            sets: Int,
            repMin: Int,
            repMax: Int,
            rest: Int,
            day: WorkoutDay
        ) -> RoutineExercise? {
            guard let ex = lookup[name] else { return nil }
            let item = RoutineExercise(
                exerciseID: ex.id,
                exerciseNameSnapshot: ex.name,
                muscleGroup: ex.muscleGroup,
                equipment: ex.equipment,
                sortOrder: sortOrder,
                targetSets: sets,
                targetRepsMin: repMin,
                targetRepsMax: repMax,
                targetWeightKg: nil,
                restSeconds: rest,
                workoutDay: day
            )
            context.insert(item)
            return item
        }

        // Split 1: Push / Pull / Legs (Mon-Sat)
        let ppl = WorkoutSplit(
            name: "Push / Pull / Legs",
            splitDescription: "Classic 6-day strength and hypertrophy rotation targeting push, pull, and lower body twice weekly.",
            isActive: true,
            sortOrder: 0
        )
        context.insert(ppl)

        let pushDay = WorkoutDay(
            name: "Push",
            notes: "Chest, shoulders, and triceps.",
            targetDurationMinutes: 60,
            scheduledWeekdays: [.monday, .thursday],
            sortOrder: 0,
            split: ppl
        )
        let pullDay = WorkoutDay(
            name: "Pull",
            notes: "Back, rear delts, and biceps.",
            targetDurationMinutes: 60,
            scheduledWeekdays: [.tuesday, .friday],
            sortOrder: 1,
            split: ppl
        )
        let legsDay = WorkoutDay(
            name: "Legs",
            notes: "Quads, hamstrings, glutes, calves, and core.",
            targetDurationMinutes: 65,
            scheduledWeekdays: [.wednesday, .saturday],
            sortOrder: 2,
            split: ppl
        )
        context.insert(pushDay)
        context.insert(pullDay)
        context.insert(legsDay)

        let pushPlan: [(String, Int, Int, Int, Int)] = [
            ("Barbell Bench Press", 4, 5, 8, 150),
            ("Incline Dumbbell Press", 3, 8, 12, 90),
            ("Overhead Barbell Press", 3, 6, 10, 120),
            ("Dumbbell Lateral Raise", 3, 12, 15, 60),
            ("Tricep Rope Pushdown", 3, 10, 15, 60),
            ("Overhead Cable Tricep Extension", 3, 10, 12, 60)
        ]
        for (idx, spec) in pushPlan.enumerated() {
            if let item = makeRoutineExercise(spec.0, sortOrder: idx, sets: spec.1, repMin: spec.2, repMax: spec.3, rest: spec.4, day: pushDay) {
                pushDay.routineExercises.append(item)
            }
        }

        let pullPlan: [(String, Int, Int, Int, Int)] = [
            ("Barbell Bent-Over Row", 4, 6, 10, 120),
            ("Lat Pulldown", 3, 8, 12, 90),
            ("Seated Cable Row", 3, 10, 12, 90),
            ("Cable Face Pull", 3, 12, 15, 60),
            ("EZ Bar Curl", 3, 8, 12, 60),
            ("Dumbbell Hammer Curl", 3, 10, 12, 60)
        ]
        for (idx, spec) in pullPlan.enumerated() {
            if let item = makeRoutineExercise(spec.0, sortOrder: idx, sets: spec.1, repMin: spec.2, repMax: spec.3, rest: spec.4, day: pullDay) {
                pullDay.routineExercises.append(item)
            }
        }

        let legsPlan: [(String, Int, Int, Int, Int)] = [
            ("Barbell Back Squat", 4, 5, 8, 180),
            ("Romanian Deadlift", 3, 8, 10, 120),
            ("Leg Press", 3, 10, 12, 120),
            ("Seated Leg Curl", 3, 10, 15, 75),
            ("Standing Calf Raise", 4, 12, 15, 60),
            ("Hanging Leg Raise", 3, 10, 15, 60)
        ]
        for (idx, spec) in legsPlan.enumerated() {
            if let item = makeRoutineExercise(spec.0, sortOrder: idx, sets: spec.1, repMin: spec.2, repMax: spec.3, rest: spec.4, day: legsDay) {
                legsDay.routineExercises.append(item)
            }
        }

        ppl.days = [pushDay, pullDay, legsDay]

        // Split 2: Upper / Lower (4-day)
        let upperLower = WorkoutSplit(
            name: "Upper / Lower",
            splitDescription: "Balanced 4-day program alternating upper and lower sessions with built-in recovery days.",
            isActive: false,
            sortOrder: 1
        )
        context.insert(upperLower)

        let upperA = WorkoutDay(
            name: "Upper A",
            notes: "Horizontal press and pull focus.",
            targetDurationMinutes: 60,
            scheduledWeekdays: [.monday],
            sortOrder: 0,
            split: upperLower
        )
        let lowerA = WorkoutDay(
            name: "Lower A",
            notes: "Quad-dominant lower session.",
            targetDurationMinutes: 60,
            scheduledWeekdays: [.tuesday],
            sortOrder: 1,
            split: upperLower
        )
        let upperB = WorkoutDay(
            name: "Upper B",
            notes: "Vertical press and pull focus.",
            targetDurationMinutes: 60,
            scheduledWeekdays: [.thursday],
            sortOrder: 2,
            split: upperLower
        )
        let lowerB = WorkoutDay(
            name: "Lower B",
            notes: "Posterior chain and hip-hinge focus.",
            targetDurationMinutes: 60,
            scheduledWeekdays: [.friday],
            sortOrder: 3,
            split: upperLower
        )
        context.insert(upperA)
        context.insert(lowerA)
        context.insert(upperB)
        context.insert(lowerB)

        let upperAPlan: [(String, Int, Int, Int, Int)] = [
            ("Barbell Bench Press", 4, 6, 8, 150),
            ("Chest-Supported Dumbbell Row", 4, 8, 12, 90),
            ("Seated Dumbbell Shoulder Press", 3, 8, 12, 90),
            ("Cable Chest Fly", 3, 12, 15, 60),
            ("Tricep Rope Pushdown", 3, 10, 12, 60),
            ("Incline Dumbbell Curl", 3, 10, 12, 60)
        ]
        for (idx, spec) in upperAPlan.enumerated() {
            if let item = makeRoutineExercise(spec.0, sortOrder: idx, sets: spec.1, repMin: spec.2, repMax: spec.3, rest: spec.4, day: upperA) {
                upperA.routineExercises.append(item)
            }
        }

        let lowerAPlan: [(String, Int, Int, Int, Int)] = [
            ("Barbell Back Squat", 4, 5, 8, 180),
            ("Dumbbell Romanian Deadlift", 3, 8, 12, 90),
            ("Bulgarian Split Squat", 3, 8, 10, 90),
            ("Leg Extension", 3, 12, 15, 75),
            ("Standing Calf Raise", 4, 12, 15, 60),
            ("Cable Crunch", 3, 12, 15, 60)
        ]
        for (idx, spec) in lowerAPlan.enumerated() {
            if let item = makeRoutineExercise(spec.0, sortOrder: idx, sets: spec.1, repMin: spec.2, repMax: spec.3, rest: spec.4, day: lowerA) {
                lowerA.routineExercises.append(item)
            }
        }

        let upperBPlan: [(String, Int, Int, Int, Int)] = [
            ("Overhead Barbell Press", 4, 5, 8, 120),
            ("Pull-Up", 3, 6, 10, 120),
            ("Incline Barbell Bench Press", 3, 8, 10, 120),
            ("Seated Cable Row", 3, 10, 12, 90),
            ("Cable Lateral Raise", 3, 12, 15, 60),
            ("EZ Bar Skull Crusher", 3, 10, 12, 75)
        ]
        for (idx, spec) in upperBPlan.enumerated() {
            if let item = makeRoutineExercise(spec.0, sortOrder: idx, sets: spec.1, repMin: spec.2, repMax: spec.3, rest: spec.4, day: upperB) {
                upperB.routineExercises.append(item)
            }
        }

        let lowerBPlan: [(String, Int, Int, Int, Int)] = [
            ("Romanian Deadlift", 4, 6, 10, 150),
            ("Hack Squat", 3, 8, 12, 120),
            ("Barbell Hip Thrust", 3, 8, 12, 120),
            ("Lying Leg Curl", 3, 10, 12, 75),
            ("Seated Calf Raise", 4, 12, 15, 60),
            ("Plank", 3, 1, 1, 60)
        ]
        for (idx, spec) in lowerBPlan.enumerated() {
            if let item = makeRoutineExercise(spec.0, sortOrder: idx, sets: spec.1, repMin: spec.2, repMax: spec.3, rest: spec.4, day: lowerB) {
                lowerB.routineExercises.append(item)
            }
        }

        upperLower.days = [upperA, lowerA, upperB, lowerB]
    }
}
