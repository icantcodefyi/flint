# English keyboard provenance

Flint vendors the keyboard from [anomalyco/hex](https://github.com/anomalyco/hex/tree/9e2ee8d3d7816fb97402c30141458cf2fdbb977d) at commit `9e2ee8d3d7816fb97402c30141458cf2fdbb977d`. The upstream [MIT license](LICENSE) credits Christopher Langton. The app displays the license and English data notices in [Acknowledgements.txt](Acknowledgements.txt), adapted from `ios/HEXMobile/AcknowledgementsView.swift`.

## Integration

`Keyboard/FlintBoardView.swift` replaces the upstream keyboard host. Its field lifecycle, callouts, haptic callbacks and layout follow `ios/HEXShared/FullKeyboard/View/FullKeyboardView.swift` and `FullKeyboardView+Settings.swift`. Flint owns the document proxy, spark, starter actions, canvas, keyboard permission checks, live mirror and practice replay. The key and accent callouts occupy the entire key plane as in the upstream host. The strip keeps the suggestion slots and dividers. Flint supplies the trailing button and starter choices.

The extension loads the five English resources from its own bundle. The decoder maps the frequency model read-only on first use. The typing journal keeps tap statistics and correction pairs in memory. With Full Access, upstream adaptive touch stores quantized key bias statistics in the app group. These contain no typed text. The learned vocabulary uses the keyboard extension's local defaults. The app group has no typing journal. Touch samples have no logger. The port excludes dictation, speech, app and capture features, downloaders, neural reranking, analytics, research runners, clipboard history and non-English models.

## Rebuilding

Regenerate the project with XcodeGen after changing the source inventory. Run the shared `FlintKeyboardTests` scheme on an iOS simulator. The logic test bundle compiles the same keyboard sources and loads its own copies of the five English resource files and the suggestion filter. The tests exercise the engine directly through the same touch methods as UIKit. Use an iPhone to check physical feedback and the extension's device memory limit.

## File mapping

Upstream paths in this table are relative to `ios/` in the pinned repository.

| Flint | Upstream | Change |
| --- | --- | --- |
| `Keyboard/Hex/AccentPicker.swift` | `HEXShared/FullKeyboard/AccentPicker.swift` | Adapted |
| `Keyboard/Hex/AdaptiveTouch.swift` | `HEXShared/FullKeyboard/AdaptiveTouch.swift` | Adapted |
| `Keyboard/Hex/AdaptiveTouchBias.swift` | `HEXShared/FullKeyboard/AdaptiveTouchBias.swift` | Unchanged |
| `Keyboard/Hex/AdaptiveTouchLabels.swift` | `HEXShared/FullKeyboard/AdaptiveTouchLabels.swift` | Unchanged |
| `Keyboard/Hex/Autocorrect/AutocorrectEngine+Accents.swift` | `HEXShared/FullKeyboard/Autocorrect/AutocorrectEngine+Accents.swift` | Adapted |
| `Keyboard/Hex/Autocorrect/AutocorrectEngine+Context.swift` | `HEXShared/FullKeyboard/Autocorrect/AutocorrectEngine+Context.swift` | Unchanged |
| `Keyboard/Hex/Autocorrect/AutocorrectEngine+Dictionaries.swift` | `HEXShared/FullKeyboard/Autocorrect/AutocorrectEngine+Dictionaries.swift` | Adapted |
| `Keyboard/Hex/Autocorrect/AutocorrectEngine+Distance.swift` | `HEXShared/FullKeyboard/Autocorrect/AutocorrectEngine+Distance.swift` | Adapted |
| `Keyboard/Hex/Autocorrect/AutocorrectEngine+OwnWords.swift` | `HEXShared/FullKeyboard/Autocorrect/AutocorrectEngine+OwnWords.swift` | Unchanged |
| `Keyboard/Hex/Autocorrect/AutocorrectEngine+Spellings.swift` | `HEXShared/FullKeyboard/Autocorrect/AutocorrectEngine+Spellings.swift` | Unchanged |
| `Keyboard/Hex/Autocorrect/AutocorrectEngine+SureFixes.swift` | `HEXShared/FullKeyboard/Autocorrect/AutocorrectEngine+SureFixes.swift` | Adapted |
| `Keyboard/Hex/Autocorrect/AutocorrectEngine+TokenPolicy.swift` | `HEXShared/FullKeyboard/Autocorrect/AutocorrectEngine+TokenPolicy.swift` | Unchanged |
| `Keyboard/Hex/Autocorrect/AutocorrectEngine+Vocabulary.swift` | `HEXShared/FullKeyboard/Autocorrect/AutocorrectEngine+Vocabulary.swift` | Adapted |
| `Keyboard/Hex/Autocorrect/AutocorrectEngine.swift` | `HEXShared/FullKeyboard/Autocorrect/AutocorrectEngine.swift` | Adapted |
| `Keyboard/Hex/Autocorrect/LearnedWordsStore.swift` | `HEXShared/FullKeyboard/Autocorrect/LearnedWordsStore.swift` | Adapted |
| `Keyboard/Hex/CompactValidWords.swift` | `HEXShared/FullKeyboard/CompactValidWords.swift` | Unchanged |
| `Keyboard/Hex/CoreHapticsKeyTickDriver.swift` | `HEXShared/FullKeyboard/CoreHapticsKeyTickDriver.swift` | Unchanged |
| `Keyboard/Hex/DeleteWordSwipe.swift` | `HEXShared/FullKeyboard/DeleteWordSwipe.swift` | Adapted |
| `Keyboard/Hex/Engine/FullKeyboardEngine+Emoji.swift` | `HEXShared/FullKeyboard/Engine/FullKeyboardEngine+Emoji.swift` | Adapted |
| `Keyboard/Hex/Engine/FullKeyboardEngine+Field.swift` | `HEXShared/FullKeyboard/Engine/FullKeyboardEngine+Field.swift` | Adapted |
| `Keyboard/Hex/Engine/FullKeyboardEngine+Flicks.swift` | `HEXShared/FullKeyboard/Engine/FullKeyboardEngine+Flicks.swift` | Adapted |
| `Keyboard/Hex/Engine/FullKeyboardEngine+HostText.swift` | `HEXShared/FullKeyboard/Engine/FullKeyboardEngine+HostText.swift` | Adapted |
| `Keyboard/Hex/Engine/FullKeyboardEngine+Keys.swift` | `HEXShared/FullKeyboard/Engine/FullKeyboardEngine+Keys.swift` | Adapted |
| `Keyboard/Hex/Engine/FullKeyboardEngine+OwnWords.swift` | `HEXShared/FullKeyboard/Engine/FullKeyboardEngine+OwnWords.swift` | Unchanged |
| `Keyboard/Hex/Engine/FullKeyboardEngine+Revert.swift` | `HEXShared/FullKeyboard/Engine/FullKeyboardEngine+Revert.swift` | Adapted |
| `Keyboard/Hex/Engine/FullKeyboardEngine+Selection.swift` | `HEXShared/FullKeyboard/Engine/FullKeyboardEngine+Selection.swift` | Adapted |
| `Keyboard/Hex/Engine/FullKeyboardEngine+SmartSpace.swift` | `HEXShared/FullKeyboard/Engine/FullKeyboardEngine+SmartSpace.swift` | Adapted |
| `Keyboard/Hex/Engine/FullKeyboardEngine+SwipeTyping.swift` | `HEXShared/FullKeyboard/Engine/FullKeyboardEngine+SwipeTyping.swift` | Adapted |
| `Keyboard/Hex/Engine/FullKeyboardEngine+Touches.swift` | `HEXShared/FullKeyboard/Engine/FullKeyboardEngine+Touches.swift` | Adapted |
| `Keyboard/Hex/Engine/FullKeyboardEngine+Trackpad.swift` | `HEXShared/FullKeyboard/Engine/FullKeyboardEngine+Trackpad.swift` | Adapted |
| `Keyboard/Hex/Engine/FullKeyboardEngine.swift` | `HEXShared/FullKeyboard/Engine/FullKeyboardEngine.swift` | Adapted |
| `Keyboard/Hex/Engine/SuggestionWorker.swift` | `HEXShared/FullKeyboard/Engine/SuggestionWorker.swift` | Adapted |
| `Keyboard/Hex/FullKeyboardPalette.swift` | `HEXShared/FullKeyboard/FullKeyboardPalette.swift` | Unchanged |
| `Keyboard/Hex/FullKeyboardSettings.swift` | `HEXShared/FullKeyboard/FullKeyboardSettings.swift` | KeyHapticStrength only |
| `Keyboard/Hex/FullKeyboardTouch.swift` | `HEXShared/FullKeyboard/FullKeyboardTouch.swift` | Adapted |
| `Keyboard/Hex/HexWordList.swift` | `HEXShared/Spelling/HexWordList.swift` | Adapted |
| `Keyboard/Hex/KeyTouchSample.swift` | UIKit touch input | Flint point and timestamp only |
| `Keyboard/Hex/KeyboardFieldKind.swift` | `HEXShared/FullKeyboard/KeyboardFieldKind.swift` | Unchanged |
| `Keyboard/Hex/KeyboardFlicks.swift` | `HEXShared/FullKeyboard/KeyboardFlicks.swift` | Adapted |
| `Keyboard/Hex/KeyboardKeyPlaneView.swift` | `HEXShared/FullKeyboard/KeyboardKeyPlaneView.swift` | Adapted |
| `Keyboard/Hex/KeyboardLanguage.swift` | `HEXShared/FullKeyboard/KeyboardLanguage.swift` | Adapted |
| `Keyboard/Hex/KeyboardLayout+CommaPeriod.swift` | `HEXShared/FullKeyboard/KeyboardLayout+CommaPeriod.swift` | Unchanged |
| `Keyboard/Hex/KeyboardLayout+NumberRow.swift` | `HEXShared/FullKeyboard/KeyboardLayout+NumberRow.swift` | Unchanged |
| `Keyboard/Hex/KeyboardLayout+Split.swift` | `HEXShared/FullKeyboard/KeyboardLayout+Split.swift` | Unchanged |
| `Keyboard/Hex/KeyboardLayout.swift` | `HEXShared/FullKeyboard/KeyboardLayout.swift` | Adapted |
| `Keyboard/Hex/KeyboardNumberPad.swift` | `HEXShared/FullKeyboard/KeyboardNumberPad.swift` | Unchanged |
| `Keyboard/Hex/KeyboardPadRows.swift` | `HEXShared/FullKeyboard/KeyboardPadRows.swift` | Adapted |
| `Keyboard/Hex/KeyboardStripView.swift` | `HEXShared/FullKeyboard/KeyboardStripView.swift` | Adapted |
| `Keyboard/Hex/KeyboardTheme.swift` | `HEXShared/FullKeyboard/KeyboardTheme.swift` | Unchanged |
| `Keyboard/Hex/LanguageLearning.swift` | `HEXShared/FullKeyboard/LanguageLearning.swift` | Adapted |
| `Keyboard/Hex/OffensiveWords.swift` | `HEXShared/FullKeyboard/OffensiveWords.swift` | Adapted |
| `Keyboard/Hex/RetroactiveWordRepair.swift` | `HEXShared/FullKeyboard/RetroactiveWordRepair.swift` | Adapted |
| `Keyboard/Hex/ReturnKeyStyle.swift` | `HEXShared/FullKeyboard/ReturnKeyStyle.swift` | Unchanged |
| `Keyboard/Hex/ShiftStateMachine.swift` | `HEXShared/FullKeyboard/ShiftStateMachine.swift` | Adapted |
| `Keyboard/Hex/SmartPunctuation.swift` | `HEXShared/FullKeyboard/SmartPunctuation.swift` | Adapted |
| `Keyboard/Hex/SwipeDecoder+Gesture.swift` | `HEXShared/FullKeyboard/SwipeDecoder+Gesture.swift` | Unchanged |
| `Keyboard/Hex/SwipeDecoder+Kinematics.swift` | `HEXShared/FullKeyboard/SwipeDecoder+Kinematics.swift` | Adapted |
| `Keyboard/Hex/SwipeDecoder.swift` | `HEXShared/FullKeyboard/SwipeDecoder.swift` | Unchanged |
| `Keyboard/Hex/SwipeTyping.swift` | `HEXShared/FullKeyboard/SwipeTyping.swift` | Includes the non-neural tie-break from SwipeTyping+NeuralLM.swift |
| `Keyboard/Hex/TextChecking.swift` | `HEXShared/FullKeyboard/TextChecking.swift` | Unchanged |
| `Keyboard/Hex/TrackpadCursor.swift` | `HEXShared/FullKeyboard/TrackpadCursor.swift` | Unchanged |
| `Keyboard/Hex/TrackpadHaptics.swift` | `HEXShared/FullKeyboard/TrackpadHaptics.swift` | Unchanged |
| `Keyboard/Hex/TrackpadSelection.swift` | `HEXShared/FullKeyboard/TrackpadSelection.swift` | Adapted |
| `Keyboard/Hex/TrackpadSelectionStrip.swift` | `HEXShared/FullKeyboard/TrackpadSelectionStrip.swift` | Adapted |
| `Keyboard/Hex/TypingDecoder+Policy.swift` | `HEXShared/FullKeyboard/TypingDecoder+Policy.swift` | Unchanged |
| `Keyboard/Hex/TypingDecoder.swift` | `HEXShared/FullKeyboard/TypingDecoder.swift` | Adapted |
| `Keyboard/Hex/TypingJournal.swift` | `HEXShared/FullKeyboard/TypingJournal.swift` | Adapted |
| `Keyboard/Hex/TypingJournalLearning.swift` | `HEXShared/FullKeyboard/TypingJournalLearning.swift` | Adapted |
| `Keyboard/Hex/TypingModel/en.hextm` | `HEXKeyboard/TypingModel/en.hextm` | Unchanged |
| `Keyboard/Hex/TypingModel/en.hxkg` | `HEXKeyboard/TypingModel/en.hxkg` | Unchanged |
| `Keyboard/Hex/TypingModel/en.names` | `HEXKeyboard/TypingModel/en.names` | Unchanged |
| `Keyboard/Hex/TypingModel/en.spellings` | `HEXKeyboard/TypingModel/en.spellings` | Unchanged |
| `Keyboard/Hex/TypingModel/en.valid` | `HEXKeyboard/TypingModel/en.valid` | Unchanged |
| `Keyboard/Hex/TypingModel/never-suggest.tsv` | `HEXShared/FullKeyboard/never-suggest.tsv` | Shared and English entries only |
| `KeyboardTests/FlintGestureTests.swift` | `HEXMobileTests/TrackpadHapticsTests.swift and HEXMobileTests/FullKeyboardEngineTests+Punctuation.swift` | English fixtures and test cases |
| `KeyboardTests/FullKeyboardEngineTests+SwipeTyping.swift` | `HEXMobileTests/FullKeyboardEngineTests+SwipeTyping.swift` | English fixtures and test cases |
| `KeyboardTests/FullKeyboardEngineTests.swift` | `HEXMobileTests/FullKeyboardEngineTests.swift and HEXMobile/FullKeyboardSnapshotStage.swift` | English fixtures and test cases |
| `KeyboardTests/LaggingField.swift` | `HEXMobileTests/LaggingField.swift` | English fixtures and test cases |
| `KeyboardTests/ShiftStateMachineTests.swift` | `HEXMobileTests/ShiftStateMachineTests.swift` | English fixtures and test cases |
| `KeyboardTests/SwipeDecoderTests.swift` | `HEXMobileTests/SwipeDecoderTests.swift` | English fixtures and test cases |
