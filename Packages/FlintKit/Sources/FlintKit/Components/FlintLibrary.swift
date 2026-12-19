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
            Nudges.self,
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
                    "- Always start with root = Screen(title, [...], subtitle?). Keep screens compact for a 390x430pt keyboard.",
                ]
            ),
            OpenUIGroup(
                "Options & Places",
                [PlaceRail.self, PlaceCard.self, OptionRail.self, Poll.self],
                notes: [
                    "- Use PlaceRail with PlaceCard items (or @Each over a Query result) and pass $selected to bind the chosen place.",
                    "- Pass PlaceCard(p.display_name, p.category, p.rating, p.price_level, null, null, p.url, $place == p.name, Action([@Set($place, p.name), @Set($url, p.url)]), p.hours_Saturday, p.area). Never pass street addresses or rupee amounts for restaurants.",
                    "- For Poll, pass optional $locked, canLock, planPlace, planDay, mapsUrl, and expectedVoters when building a lockable group plan.",
                ]
            ),
            OpenUIGroup(
                "Controls & Split",
                [Choices.self, TimePicker.self, Split.self, FlintStepper.self, FlintToggle.self, Checklist.self, Nudges.self],
                notes: [
                    "- Initialize every $variable with a sensible default so Reply is ready to send immediately.",
                    "- For Split, bind $shares as a map of person name to weight (1 = full, 0.5 = half, 0 = excluded, or night/day count) and use @SplitSummary(total, $shares, currency) in Reply.",
                    "- Optionally include Nudges([\"Cheaper\", \"Closer\", \"Later\"]) (up to 3 short follow-up chips) just before Reply.",
                ]
            ),
            OpenUIGroup(
                "Info & Reply",
                [Callout.self, MapLink.self, Reply.self],
                notes: [
                    "- Every Screen MUST end with exactly one Reply child. Put any Maps URL last in Reply.text (rendered as a compact Maps chip, never a raw URL).",
                    "- Compose Reply.text using + with $variables and @SplitSummary / @Join / @FormatPrice so it updates live on every tap.",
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
