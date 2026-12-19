import OpenUI

/// The complete OpenUI component library for Flint's keyboard and iMessage canvas.
public enum FlintLibrary {
    public static let library = OpenUILibrary(
        root: Screen.self,
        components: [
            // Layout & typography
            Screen.self,
            Stack.self,
            Row.self,
            FlintText.self,
            Caption.self,
            // Places & options
            PlaceCard.self,
            PlaceRail.self,
            OptionRail.self,
            // Decisions & inputs
            Choices.self,
            TimePicker.self,
            Poll.self,
            Split.self,
            FlintStepper.self,
            FlintToggle.self,
            Checklist.self,
            // Context & output
            Callout.self,
            MapLink.self,
            Reply.self,
        ],
        componentGroups: [
            OpenUIGroup(
                "Layout",
                [Screen.self, Stack.self, Row.self, FlintText.self, Caption.self],
                notes: [
                    "- Always start with root = Screen(title, [...], subtitle?). Keep screens compact for a 390x400pt keyboard.",
                ]
            ),
            OpenUIGroup(
                "Options & Places",
                [PlaceRail.self, PlaceCard.self, OptionRail.self, Poll.self],
                notes: [
                    "- Use PlaceRail with PlaceCard items (or @Each over a Query result) and pass $selected to bind the chosen place.",
                    "- To update multiple fields (like place + price + mapsUrl) on tap, pass Action([@Set($place, p.name), @Set($url, p.mapsUrl)]) to PlaceCard's onSelect.",
                ]
            ),
            OpenUIGroup(
                "Controls & Split",
                [Choices.self, TimePicker.self, Split.self, FlintStepper.self, FlintToggle.self, Checklist.self],
                notes: [
                    "- Initialize every $variable with a sensible default so Reply is ready to send immediately.",
                    "- For Split, bind $shares as a map of person name to weight (1 = full, 0.5 = half, 0 = excluded, or day count) and use @SplitSummary(total, $shares, currency) in Reply.",
                ]
            ),
            OpenUIGroup(
                "Info & Reply",
                [Callout.self, MapLink.self, Reply.self],
                notes: [
                    "- Every Screen MUST end with exactly one Reply child. Compose Reply.text using + with $variables and @SplitSummary / @Join / @FormatPrice so it updates live on every tap.",
                ]
            ),
        ],
        functions: [
            FormatPrice.self,
            SplitSummary.self,
            Join.self,
        ]
    )
}
