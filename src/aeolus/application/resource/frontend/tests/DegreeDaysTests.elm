module DegreeDaysTests exposing (suite)

import Dates exposing (formatRataDie, fromRataDie, parseDateToRataDie, toRataDie)
import DegreeDays exposing (Convention, Limit(..), Mode(..), Season, analyse, conventions, defaultConvention, degreeDays, seasonLabel, seasons)
import Expect
import List.Extra
import Readings exposing (Reading)
import Test exposing (Test, describe, test)


{-| One reading of the same temperature for every day from the first to the last date.
-}
constant : Float -> String -> String -> List Reading
constant temperature from to =
    Maybe.map2 List.range (parseDateToRataDie from) (parseDateToRataDie to)
        |> Maybe.withDefault []
        |> List.map
            (\rd ->
                let
                    { year, month, day } =
                        fromRataDie rd
                in
                { value = temperature
                , date = String.join "-" [ String.fromInt year, pad month, pad day ]
                }
            )


pad : Int -> String
pad =
    String.fromInt >> String.padLeft 2 '0'


heating : List Reading -> List Season
heating =
    seasons Heating (defaultConvention Heating)


analyseLatest : Mode -> List Season -> Maybe DegreeDays.Analysis
analyseLatest mode all =
    List.Extra.last all |> Maybe.andThen (analyse mode all Nothing)


byLabel : Mode -> String -> Float -> Maybe Float
byLabel mode prefix temperature =
    conventions mode
        |> List.Extra.find (\c -> String.startsWith prefix c.label)
        |> Maybe.map (\c -> degreeDays c temperature)


closeTo : Float -> Maybe Float -> Expect.Expectation
closeTo expected =
    Maybe.map (Expect.within (Expect.Absolute 0.0001) expected)
        >> Maybe.withDefault (Expect.fail "expected a value")


degreeDaysTests : Test
degreeDaysTests =
    describe "degreeDays"
        [ test "Eurostat heating counts up to the base of 18" <|
            \_ -> byLabel Heating "Eurostat" 5 |> closeTo 13
        , test "Eurostat heating still counts a day at exactly 15" <|
            \_ -> byLabel Heating "Eurostat" 15 |> closeTo 3
        , test "Eurostat heating ignores a day just above 15" <|
            \_ -> byLabel Heating "Eurostat" 15.1 |> closeTo 0
        , test "below freezing" <|
            \_ -> byLabel Heating "Eurostat" -10 |> closeTo 28
        , test "Germany does not count a day at exactly 15" <|
            \_ -> byLabel Heating "Deutschland" 15 |> closeTo 0
        , test "Germany counts up to the base of 20" <|
            \_ -> byLabel Heating "Deutschland" 14 |> closeTo 6
        , test "Austria counts a day at exactly 12" <|
            \_ -> byLabel Heating "Österreich" 12 |> closeTo 8
        , test "Austria ignores a day above 12" <|
            \_ -> byLabel Heating "Österreich" 12.5 |> closeTo 0
        , test "Eurostat cooling counts from 24" <|
            \_ -> byLabel Cooling "Eurostat" 24 |> closeTo 3
        , test "Eurostat cooling ignores 23.9" <|
            \_ -> byLabel Cooling "Eurostat" 23.9 |> closeTo 0
        , test "simple cooling" <|
            \_ -> byLabel Cooling "Einfach" 20.3 |> closeTo 2
        ]


seasonsTests : Test
seasonsTests =
    describe "seasons"
        [ test "a heating season runs from July to June" <|
            \_ ->
                constant 10 "2024-06-30" "2024-07-01"
                    |> heating
                    |> List.map .year
                    |> Expect.equal [ 2023, 2024 ]
        , test "a cooling season is a calendar year" <|
            \_ ->
                constant 30 "2023-12-31" "2024-01-01"
                    |> seasons Cooling (defaultConvention Cooling)
                    |> List.map (\s -> ( s.year, s.total ))
                    |> Expect.equal [ ( 2023, 9 ), ( 2024, 9 ) ]
        , test "sums up a whole season, leap day included" <|
            \_ ->
                constant 8 "2023-07-01" "2024-06-30"
                    |> heating
                    |> List.map (\s -> ( s.total, s.missing, s.complete ))
                    |> Expect.equal [ ( 3660, 0, True ) ]
        , test "a running season is not complete, but its future days are not missing" <|
            \_ ->
                constant 8 "2025-07-01" "2025-12-15"
                    |> heating
                    |> List.map (\s -> ( s.missing, s.complete ))
                    |> Expect.equal [ ( 0, False ) ]
        , test "counts missing days and drops the season from the averages" <|
            \_ ->
                (constant 8 "2023-07-01" "2024-01-10" ++ constant 8 "2024-01-17" "2024-06-30")
                    |> heating
                    |> List.map (\s -> ( s.missing, s.complete ))
                    |> Expect.equal [ ( 6, False ) ]
        , test "does not depend on the order of the readings" <|
            \_ ->
                constant 8 "2023-07-01" "2024-06-30"
                    |> List.reverse
                    |> heating
                    |> Expect.equal (heating (constant 8 "2023-07-01" "2024-06-30"))
        , test "no readings, no seasons" <|
            \_ -> heating [] |> Expect.equal []
        , test "labels" <|
            \_ ->
                [ seasonLabel Heating 2026, seasonLabel Heating 1999, seasonLabel Cooling 2026 ]
                    |> Expect.equal [ "2026/27", "1999/00", "2026" ]
        ]


{-| Two complete seasons (10 and 6 Kd per day) and a running one (8 Kd per day)
up to Dec 15: 168 days since July 1.
-}
running : Maybe DegreeDays.Analysis
running =
    (constant 8 "2023-07-01" "2024-06-30"
        ++ constant 12 "2024-07-01" "2025-06-30"
        ++ constant 10 "2025-07-01" "2025-12-15"
    )
        |> heating
        |> analyseLatest Heating


analyseTests : Test
analyseTests =
    describe "analyse"
        [ test "only compares up to the same calendar day" <|
            \_ ->
                running
                    |> Maybe.map (\a -> ( a.season.total, a.average, List.length a.references ))
                    |> Expect.equal (Just ( 1344, Just 1344, 2 ))
        , test "compares a running month with the same days only" <|
            \_ ->
                running
                    |> Maybe.andThen (.months >> List.Extra.find (\m -> m.month == 12))
                    |> Expect.equal
                        (Just
                            { month = 12
                            , current = Just 120
                            , average = Just 120
                            , until = Just (toRataDie 2025 12 15)
                            }
                        )
        , test "a month in the future only has an average" <|
            \_ ->
                running
                    |> Maybe.andThen (.months >> List.Extra.find (\m -> m.month == 1))
                    |> Expect.equal (Just { month = 1, current = Nothing, average = Just 248, until = Nothing })
        , test "the running total stops at the latest reading" <|
            \_ ->
                running
                    |> Maybe.map (.rows >> List.filter (\r -> r.current /= Nothing) >> List.reverse >> List.head)
                    |> Maybe.andThen identity
                    |> Maybe.map (\r -> ( formatRataDie r.position, r.current, ( r.low, r.high ) ))
                    |> Expect.equal (Just ( "15.12", Just 1344, ( Just 1008, Just 1680 ) ))
        , test "seasons without a leap day line up with those that have one" <|
            \_ ->
                running
                    |> Maybe.andThen (.rows >> List.Extra.last)
                    |> Maybe.map (\r -> ( formatRataDie r.position, r.low, r.high ))
                    -- 365 * 6 and 366 * 10
                    |> Expect.equal (Just ( "30.06", Just 2190, Just 3660 ))
        , test "a month that just ended is not marked as running" <|
            \_ ->
                constant 10 "2025-01-01" "2025-02-28"
                    |> seasons Cooling (defaultConvention Cooling)
                    |> analyseLatest Cooling
                    |> Maybe.map (.months >> List.filterMap .until)
                    |> Expect.equal (Just [])
        , test "works without any complete season" <|
            \_ ->
                constant 8 "2025-11-01" "2025-12-15"
                    |> heating
                    |> analyseLatest Heating
                    |> Maybe.map (\a -> ( a.average, a.season.missing ))
                    |> Expect.equal (Just ( Nothing, 123 ))
        ]


suite : Test
suite =
    describe "DegreeDays" [ degreeDaysTests, seasonsTests, analyseTests ]
