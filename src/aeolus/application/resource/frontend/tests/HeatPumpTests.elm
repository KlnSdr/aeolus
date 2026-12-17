module HeatPumpTests exposing (suite)

import Dates exposing (fromRataDie, toRataDie)
import DegreeDays exposing (Mode(..), Season, defaultConvention)
import Expect exposing (FloatingPointTolerance(..))
import HeatPump exposing (Month, analyse, fit, monthFromString, monthIndex, monthToString, months)
import MonthlyValues exposing (MonthlyValue)
import Readings exposing (Reading)
import Test exposing (Test, describe, test)


{-| Cold in January, warm in July, with a different temperature every day.
-}
readings : Int -> Int -> List Reading
readings from to =
    List.range from to
        |> List.map
            (\rd ->
                { date = iso rd
                , value = 10 - 11 * cos (2 * pi * toFloat (rd - toRataDie 2022 1 20) / 365.25) + 3 * sin (toFloat rd)
                }
            )


iso : Int -> String
iso rataDie =
    let
        { year, month, day } =
            fromRataDie rataDie

        pad =
            String.fromInt >> String.padLeft 2 '0'
    in
    String.join "-" [ String.fromInt year, pad month, pad day ]


seasonsUntil : Int -> List Season
seasonsUntil to =
    readings (toRataDie 2021 1 1) to |> DegreeDays.seasons Heating (defaultConvention Heating)


allSeasons : List Season
allSeasons =
    seasonsUntil (toRataDie 2025 12 31)


value : Int -> Int -> Int -> MonthlyValue
value year month power =
    { date = iso (toRataDie year month 1)
    , owner = ""
    , operatingHoursHeating = 0
    , operatingHoursWater = 0
    , operatingHoursTwo = 0
    , highTariffPower = power // 2
    , lowTariffPower = power - power // 2
    , householdPower = 0
    , householdWater = 0
    , tariffPrices = { centsHighTariff = 0, centsLowTariff = 0, centsHouseholdPower = 0 }
    }


replacement : Int
replacement =
    monthIndex 2023 10


{-| What a heat pump with a known demand uses: the old one 4 kWh per day and
1 kWh per Kd, the new one 2.5 and 0.5. The first value is the meter reading.
-}
values : List MonthlyValue
values =
    months allSeasons []
        |> List.map
            (\m ->
                if m.index == monthIndex 2021 1 then
                    value m.year m.month 40000

                else if m.index < replacement then
                    value m.year m.month (round (4 * toFloat m.days + m.degreeDays))

                else
                    value m.year m.month (round (2.5 * toFloat m.days + 0.5 * m.degreeDays))
            )


isNew : Month -> Bool
isNew month =
    month.index >= replacement


change : Int -> Int -> (Int -> Int) -> List MonthlyValue -> List MonthlyValue
change year month f =
    List.map
        (\v ->
            if v.date == iso (toRataDie year month 1) then
                value year month (f (v.highTariffPower + v.lowTariffPower))

            else
                v
        )


remove : Int -> Int -> List MonthlyValue -> List MonthlyValue
remove year month =
    List.filter (\v -> v.date /= iso (toRataDie year month 1))


monthOf : Int -> Int -> List Month -> Maybe Month
monthOf year month =
    List.filter (\m -> m.index == monthIndex year month) >> List.head


expectFit : Float -> Float -> Maybe HeatPump.Fit -> Expect.Expectation
expectFit base perDegreeDay =
    Maybe.map
        (Expect.all
            [ .base >> Expect.within (Absolute 0.05) base
            , .perDegreeDay >> Expect.within (Absolute 0.01) perDegreeDay
            ]
        )
        >> Maybe.withDefault (Expect.fail "expected a fit")


monthsTests : Test
monthsTests =
    describe "months"
        [ test "joins both tariffs with the weather of the same month" <|
            \_ ->
                months allSeasons [ value 2024 1 99, value 2024 2 201 ]
                    |> monthOf 2024 2
                    |> Maybe.map (\m -> ( m.days, m.power, m.afterGap ))
                    |> Expect.equal (Just ( 29, Just 201, False ))
        , test "a missing month does not shift the others" <|
            \_ ->
                months allSeasons (remove 2024 3 values)
                    |> List.filter (\m -> m.power == Nothing || m.afterGap)
                    |> List.map (\m -> ( m.year, m.month, m.afterGap ))
                    |> Expect.equal [ ( 2021, 1, True ), ( 2024, 3, False ), ( 2024, 4, True ) ]
        , test "the running month ends at the latest reading" <|
            \_ ->
                months (seasonsUntil (toRataDie 2025 11 21)) values
                    |> List.filter (\m -> m.until /= Nothing)
                    |> List.map (\m -> ( m.month, m.days, m.hasAllDays ))
                    |> Expect.equal [ ( 11, 21, True ) ]
        , test "a month that just ended is not running" <|
            \_ ->
                months (seasonsUntil (toRataDie 2025 12 31)) values
                    |> List.filterMap .until
                    |> Expect.equal []
        , test "notices days without a temperature" <|
            \_ ->
                readings (toRataDie 2024 1 1) (toRataDie 2024 3 31)
                    |> List.filter (\r -> r.date /= "2024-02-10")
                    |> DegreeDays.seasons Heating (defaultConvention Heating)
                    |> (\seasons -> months seasons values)
                    |> List.map .hasAllDays
                    |> Expect.equal [ True, False, True ]
        ]


fitTests : Test
fitTests =
    describe "fit"
        [ test "finds the demand of the old heat pump, without the first meter reading" <|
            \_ -> months allSeasons values |> List.filter (not << isNew) |> fit |> expectFit 4 1
        , test "finds the demand of the new heat pump" <|
            \_ -> months allSeasons values |> List.filter isNew |> fit |> expectFit 2.5 0.5
        , test "is not thrown off by a few wrong readings" <|
            \_ ->
                values
                    |> change 2024 9 (\kwh -> kwh - 40)
                    |> change 2024 11 (\kwh -> kwh * 2)
                    |> change 2024 12 (\_ -> 0)
                    |> months allSeasons
                    |> List.filter isNew
                    |> fit
                    |> Maybe.map
                        (Expect.all
                            [ .base >> Expect.within (Absolute 0.15) 2.5
                            , .perDegreeDay >> Expect.within (Absolute 0.03) 0.5
                            ]
                        )
                    |> Maybe.withDefault (Expect.fail "expected a fit")
        , test "needs a full year" <|
            \_ -> months allSeasons values |> List.filter isNew |> List.take 11 |> fit |> Expect.equal Nothing
        , test "does not divide by zero if the weather is always the same" <|
            \_ ->
                List.range (toRataDie 2022 1 1) (toRataDie 2023 12 31)
                    |> List.map (\rd -> { date = iso rd, value = 20 })
                    |> DegreeDays.seasons Heating (defaultConvention Heating)
                    |> (\seasons -> months seasons values)
                    |> fit
                    |> Expect.equal Nothing
        ]


analyseTests : Test
analyseTests =
    let
        season year monthlyValues =
            months allSeasons monthlyValues |> analyse (Just replacement) year
    in
    describe "analyse"
        [ test "months are in season order" <|
            \_ ->
                season 2024 values
                    |> Maybe.map (.comparisons >> List.map .month)
                    |> Expect.equal (Just [ 7, 8, 9, 10, 11, 12, 1, 2, 3, 4, 5, 6 ])
        , test "normal use matches what is expected" <|
            \_ ->
                season 2024 values
                    |> Maybe.andThen .totals
                    |> Maybe.map (\t -> ( t.months, abs (t.power / t.expected - 1) < 0.01 ))
                    |> Expect.equal (Just ( 12, True ))
        , test "a season does not influence its own expectation" <|
            \_ ->
                List.foldl (\m -> change 2024 m (\kwh -> kwh * 2)) values (List.range 7 12)
                    |> season 2024
                    |> Maybe.andThen .fit
                    |> expectFit 2.5 0.5
        , test "compares every month with its own heat pump in the season of the replacement" <|
            \_ ->
                season 2023 values
                    |> Maybe.map
                        (.comparisons
                            >> List.map .isUnusual
                        )
                    |> Expect.equal (Just (List.repeat 12 False))
        , test "counts only the months of the new heat pump for the old one" <|
            \_ ->
                season 2023 values
                    |> Maybe.andThen .oldDevice
                    |> Maybe.map (\t -> ( t.months, t.power < 0.7 * t.expected ))
                    |> Expect.equal (Just ( 9, True ))
        , test "seasons before the replacement use the old fit and have no old heat pump to compare" <|
            \_ ->
                season 2022 values
                    |> Maybe.map (\a -> ( a.isNewDevice, a.oldDevice, a.totals |> Maybe.map .months ))
                    |> Expect.equal (Just ( False, Nothing, Just 12 ))
        , test "without a replacement all months belong together" <|
            \_ ->
                months allSeasons values
                    |> analyse Nothing 2024
                    |> Maybe.map (\a -> ( a.isNewDevice, a.oldDevice, List.length a.otherDevice ))
                    |> Expect.equal (Just ( True, Nothing, 0 ))
        , test "a value after a gap is reported instead of compared" <|
            \_ ->
                season 2023 (remove 2024 3 values)
                    |> Maybe.map
                        (\a ->
                            ( List.map .month a.gaps
                            , a.comparisons |> List.filter (\c -> c.power == Nothing) |> List.map .month
                            )
                        )
                    |> Expect.equal (Just ( [ 4 ], [ 3, 4 ] ))
        , test "the running month has an expectation, but no use yet" <|
            \_ ->
                months (seasonsUntil (toRataDie 2025 11 21)) (values |> remove 2025 11 |> remove 2025 12)
                    |> analyse (Just replacement) 2025
                    |> Maybe.map
                        (\a ->
                            ( a.comparisons
                                |> List.filter (\c -> c.until /= Nothing)
                                |> List.map (\c -> ( c.month, c.power, c.expected /= Nothing ))
                            , a.totals |> Maybe.map .months
                            )
                        )
                    |> Expect.equal (Just ( [ ( 11, Nothing, True ) ], Just 4 ))
        , test "nothing to show without monthly values" <|
            \_ -> season 2024 [] |> Expect.equal Nothing
        , test "only large differences are unusual" <|
            \_ ->
                noisy
                    |> change 2025 2 (\kwh -> kwh + 25)
                    |> season 2024
                    |> Maybe.map (.comparisons >> List.filter .isUnusual >> List.map .month)
                    |> Expect.equal (Just [ 2 ])
        , test "what counts as large depends on the readings of the user" <|
            \_ ->
                List.map (\v -> times 10 v) noisy
                    |> change 2025 2 (\kwh -> kwh + 25)
                    |> season 2024
                    |> Maybe.map (.comparisons >> List.filter .isUnusual >> List.map .month)
                    |> Expect.equal (Just [])
        ]


{-| The values are a little off in every month, like real ones.
-}
noisy : List MonthlyValue
noisy =
    values
        |> List.indexedMap
            (\i v ->
                value (yearOf v) (monthNumberOf v) (v.highTariffPower + v.lowTariffPower + modBy 3 i * 5 - 5)
            )


times : Int -> MonthlyValue -> MonthlyValue
times factor v =
    value (yearOf v) (monthNumberOf v) (factor * (v.highTariffPower + v.lowTariffPower))


yearOf : MonthlyValue -> Int
yearOf =
    .date >> String.left 4 >> String.toInt >> Maybe.withDefault 0


monthNumberOf : MonthlyValue -> Int
monthNumberOf =
    .date >> String.slice 5 7 >> String.toInt >> Maybe.withDefault 0


settingTests : Test
settingTests =
    describe "the stored month"
        [ test "is readable" <|
            \_ -> monthIndex 2023 10 |> monthToString |> Expect.equal "2023-10"
        , test "can be read back, also in January and December" <|
            \_ ->
                [ monthIndex 2024 1, monthIndex 2024 12 ]
                    |> List.map (monthToString >> monthFromString)
                    |> Expect.equal [ Just (monthIndex 2024 1), Just (monthIndex 2024 12) ]
        , test "is ignored if it is not a month" <|
            \_ ->
                List.map monthFromString [ "", "abc", "2023", "2023-13", "2023-00", "2023-10-01" ]
                    |> List.filterMap identity
                    |> Expect.equal []
        ]


suite : Test
suite =
    describe "HeatPump" [ monthsTests, fitTests, analyseTests, settingTests ]
