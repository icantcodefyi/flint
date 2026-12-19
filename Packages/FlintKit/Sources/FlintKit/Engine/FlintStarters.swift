/// Handwritten OpenUI programs shared with the component gallery.
public enum FlintStarters {
    public static let late = card(FlintFixtures.starterLate)
    public static let when = card(FlintFixtures.starterWhen)
    public static let split = card(FlintFixtures.starterSplit)

    private static func card(_ fixture: FlintFixture) -> FlintCard {
        FlintCard(title: fixture.name, program: fixture.program, stateJSON: "{}")
    }
}
