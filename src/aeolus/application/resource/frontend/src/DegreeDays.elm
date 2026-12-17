module DegreeDays exposing
    ( Analysis
    , Convention
    , Limit(..)
    , Mode(..)
    , Month
    , Row
    , Season
    , SeasonDay
    , analyse
    , conventions
    , defaultConvention
    , degreeDays
    , maxMissingDays
    , monthStarts
    , seasonLabel
    , seasonYear
    , seasons
    )

{-| Heating and cooling degree days, derived from the 24h average temperatures.

Every reading is a complete 24h average (imported at 19:30), so there is no
"half finished" current day: until the import ran, today simply has no reading
and everything here ends at the latest reading.

-}

import Dates exposing (fromRataDie, parseDateToRataDie, toRataDie)
import Dict exposing (Dict)
import List.Extra
import Readings exposing (Reading)


type Mode
    = Heating
    | Cooling


{-| Which days count at all, e.g. `AtMost 15`: only days up to 15 °C.
-}
type Limit
    = AtMost Float
    | Below Float
    | AtLeast Float
    | Above Float


type alias Convention =
    { label : String
    , base : Float
    , limit : Limit
    }


eurostatHeating : Convention
eurostatHeating =
    { label = "Eurostat (18/15 °C)", base = 18, limit = AtMost 15 }


eurostatCooling : Convention
eurostatCooling =
    { label = "Eurostat (21/24 °C)", base = 21, limit = AtLeast 24 }


defaultConvention : Mode -> Convention
defaultConvention mode =
    case mode of
        Heating ->
            eurostatHeating

        Cooling ->
            eurostatCooling


conventions : Mode -> List Convention
conventions mode =
    case mode of
        Heating ->
            [ eurostatHeating
            , { label = "Deutschland (20/15 °C)", base = 20, limit = Below 15 }
            , { label = "Österreich/Schweiz (20/12 °C)", base = 20, limit = AtMost 12 }
            ]

        Cooling ->
            [ eurostatCooling
            , { label = "Einfach (18,3 °C)", base = 18.3, limit = Above 18.3 }
            ]


{-| The degree days of a single day with the given average temperature.
-}
degreeDays : Convention -> Float -> Float
degreeDays convention temperature =
    let
        counts =
            case convention.limit of
                AtMost limit ->
                    temperature <= limit

                Below limit ->
                    temperature < limit

                AtLeast limit ->
                    temperature >= limit

                Above limit ->
                    temperature > limit
    in
    if counts then
        abs (temperature - convention.base)

    else
        0



-- SEASONS


type alias SeasonDay =
    { rataDie : Int
    , position : Int
    , temperature : Float
    , value : Float
    }


{-| `year` is the year the season starts in. `days` is sorted by date and never
empty. `missing` counts the days without a reading up to the latest reading.
-}
type alias Season =
    { year : Int
    , days : List SeasonDay
    , total : Float
    , missing : Int
    , complete : Bool
    }


{-| Seasons with more missing days are not used for averages: a missing day adds
nothing to the sum, so they would look milder than they were.
-}
maxMissingDays : Int
maxMissingDays =
    5


{-| Heating seasons run from July to June, so that a winter is not split.
-}
firstMonth : Mode -> Int
firstMonth mode =
    case mode of
        Heating ->
            7

        Cooling ->
            1


seasonStart : Mode -> Int -> Int
seasonStart mode year =
    toRataDie year (firstMonth mode) 1


seasonEnd : Mode -> Int -> Int
seasonEnd mode year =
    seasonStart mode (year + 1) - 1


seasonYear : Mode -> Int -> Int
seasonYear mode rataDie =
    let
        { year, month } =
            fromRataDie rataDie
    in
    if month >= firstMonth mode then
        year

    else
        year - 1


seasonLabel : Mode -> Int -> String
seasonLabel mode year =
    case mode of
        Heating ->
            String.fromInt year
                ++ "/"
                ++ String.padLeft 2 '0' (String.fromInt (modBy 100 (year + 1)))

        Cooling ->
            String.fromInt year


{-| A season that contains a Feb 29, so every calendar day has its own place.
-}
referenceYear : Mode -> Int
referenceYear mode =
    case mode of
        Heating ->
            2023

        Cooling ->
            2024


{-| The same calendar day in the reference season. This is what lines up the
days of different years, independent of leap years.
-}
positionOf : Mode -> Int -> Int
positionOf mode rataDie =
    let
        { month, day } =
            fromRataDie rataDie
    in
    if month >= firstMonth mode then
        toRataDie (referenceYear mode) month day

    else
        toRataDie (referenceYear mode + 1) month day


positions : Mode -> List Int
positions mode =
    List.range (seasonStart mode (referenceYear mode)) (seasonEnd mode (referenceYear mode))


{-| The months in season order, with the position of their first day.
-}
monthStarts : Mode -> List ( Int, Int )
monthStarts mode =
    positions mode
        |> List.filterMap
            (\position ->
                let
                    { day, month } =
                        fromRataDie position
                in
                if day == 1 then
                    Just ( month, position )

                else
                    Nothing
            )


{-| All seasons that have readings, oldest first.
-}
seasons : Mode -> Convention -> List Reading -> List Season
seasons mode convention readings =
    let
        temperatures : Dict Int Float
        temperatures =
            readings
                |> List.filterMap
                    (\r -> parseDateToRataDie r.date |> Maybe.map (\rd -> ( rd, r.value )))
                |> Dict.fromList

        latest =
            Dict.keys temperatures |> List.maximum |> Maybe.withDefault 0

        addDay rataDie temperature =
            Dict.update (seasonYear mode rataDie)
                (\days ->
                    Just
                        ({ rataDie = rataDie
                         , position = positionOf mode rataDie
                         , temperature = temperature
                         , value = degreeDays convention temperature
                         }
                            :: Maybe.withDefault [] days
                        )
                )

        toSeason ( year, days ) =
            let
                end =
                    seasonEnd mode year

                missing =
                    min end latest - seasonStart mode year + 1 - List.length days
            in
            { year = year
            , days = days
            , total = List.sum (List.map .value days)
            , missing = missing
            , complete = end <= latest && missing <= maxMissingDays
            }
    in
    -- foldr, so that consing the days leaves them sorted by date
    Dict.foldr addDay Dict.empty temperatures
        |> Dict.toList
        |> List.map toSeason



-- ANALYSIS


{-| The running totals of one calendar day.
`average`, `low` and `high` describe the reference seasons.
-}
type alias Row =
    { position : Int
    , current : Maybe Float
    , comparison : Maybe Float
    , average : Maybe Float
    , low : Maybe Float
    , high : Maybe Float
    }


{-| `until` is set to the latest day if the month is not over yet. The average
then only covers the same days, otherwise the month would always look too mild.
-}
type alias Month =
    { month : Int
    , current : Maybe Float
    , average : Maybe Float
    , until : Maybe Int
    }


{-| `average` and `comparison` only count up to the same calendar day as the
latest reading of the season.
-}
type alias Analysis =
    { season : Season
    , latestDay : SeasonDay
    , average : Maybe Float
    , comparison : Maybe Float
    , references : List Season
    , rows : List Row
    , months : List Month
    }


{-| Compare a season with all other complete seasons and one hand-picked season.
-}
analyse : Mode -> List Season -> Maybe Season -> Season -> Maybe Analysis
analyse mode allSeasons comparison season =
    List.Extra.last season.days
        |> Maybe.map
            (\latestDay ->
                let
                    references =
                        allSeasons |> List.filter (\s -> s.complete && s.year /= season.year)

                    upToLatest day =
                        day.position <= latestDay.position
                in
                { season = season
                , latestDay = latestDay
                , average = references |> List.map (sumOf upToLatest) |> mean
                , comparison = comparison |> Maybe.map (sumOf upToLatest)
                , references = references
                , rows = toRows mode references comparison season
                , months = monthStarts mode |> List.map (Tuple.first >> toMonth references season latestDay)
                }
            )


sumOf : (SeasonDay -> Bool) -> Season -> Float
sumOf predicate season =
    season.days |> List.filter predicate |> List.map .value |> List.sum


mean : List Float -> Maybe Float
mean values =
    case values of
        [] ->
            Nothing

        _ ->
            Just (List.sum values / toFloat (List.length values))


toRows : Mode -> List Season -> Maybe Season -> Season -> List Row
toRows mode references comparison season =
    let
        referenceTotals =
            List.map (runningTotals mode) references

        at position totals =
            Dict.get position totals

        currentTotals =
            runningTotals mode season

        comparisonTotals =
            comparison |> Maybe.map (runningTotals mode) |> Maybe.withDefault Dict.empty
    in
    positions mode
        |> List.map
            (\position ->
                let
                    values =
                        List.filterMap (at position) referenceTotals
                in
                { position = position
                , current = at position currentTotals
                , comparison = at position comparisonTotals
                , average = mean values
                , low = List.minimum values
                , high = List.maximum values
                }
            )


{-| The running total for every position between the first and the last reading.
Positions without a reading (gaps, Feb 29) keep the total of the day before.
Complete seasons always cover the whole season.
-}
runningTotals : Mode -> Season -> Dict Int Float
runningTotals mode season =
    let
        values =
            season.days |> List.map (\d -> ( d.position, d.value )) |> Dict.fromList

        isCovered position =
            season.complete
                || (Maybe.map2 (\first last -> first.position <= position && position <= last.position)
                        (List.head season.days)
                        (List.Extra.last season.days)
                        |> Maybe.withDefault False
                   )

        step position ( total, result ) =
            let
                newTotal =
                    total + (Dict.get position values |> Maybe.withDefault 0)
            in
            ( newTotal, Dict.insert position newTotal result )
    in
    positions mode
        |> List.filter isCovered
        |> List.foldl step ( 0, Dict.empty )
        |> Tuple.second


toMonth : List Season -> Season -> SeasonDay -> Int -> Month
toMonth references season latestDay month =
    let
        isInMonth day =
            (fromRataDie day.position).month == month

        isOver =
            (fromRataDie (latestDay.rataDie + 1)).month /= month

        until =
            if isInMonth latestDay && not isOver then
                Just latestDay.rataDie

            else
                Nothing

        isCompared day =
            isInMonth day && (until == Nothing || day.position <= latestDay.position)
    in
    { month = month
    , current =
        if List.any isInMonth season.days then
            Just (sumOf isInMonth season)

        else
            Nothing
    , average = references |> List.map (sumOf isCompared) |> mean
    , until = until
    }
