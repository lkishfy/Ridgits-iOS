# Quiz logic tests

Tests for the quiz's answer rules, counts, key migration and compatibility scoring. They compile
the app's own files from `Ridgits/Quiz` (through symlinks in `Sources/QuizLogic`) and run on macOS
without the simulator.

Run from the repository root:

    swift test --package-path Tests/QuizLogicTests

`Tests/QuizLogicTests/Fixtures/quiz-compatibility-fixtures.json` is a copy of the file of the same
name in the API repo (`src/lib/matching/`). Both repos must give those stored quizzes the same scores.
