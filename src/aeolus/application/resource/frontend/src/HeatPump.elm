module HeatPump exposing
    ( Analysis
    , Comparison
    , Fit
    , Month
    , Totals
    , analyse
    , expected
    , fit
    , monthFromString
    , monthIndex
    , monthToString
    , months
    )

import Dates exposing (fromRataDie, parseDateToRataDie, toRataDie)
import DegreeDays exposing (Mode(..), Season, SeasonDay)
import Dict exposing (Dict)
import List.Extra
import MonthlyValues exposing (MonthlyValue)


minMonths : Int
minMonths =
    12


oldDeviceMonths : Int
oldDeviceMonths =
    60


monthIndex : Int -> Int -> Int
monthIndex year month =
    year * 12 + month - 1


monthToString : Int -> String
monthToString index =
    String.fromInt (index // 12) ++ "-" ++ String.padLeft 2 '0' (String.fromInt (modBy 12 index + 1))


monthFromString : String -> Maybe Int
monthFromString string =
    case String.split "-" string |> List.map String.toInt of
        [ Just year, Just month ] ->
            if year >= 1 && month >= 1 && month <= 12 then
                Just (monthIndex year month)

            else
                Nothing

        _ ->
            Nothing


type alias Month =
    { index : Int
    , year : Int
    , month : Int
    , days : Int
    , degreeDays : Float
    , hasAllDays : Bool
    , until : Maybe Int
    , power : Maybe Int
    , afterGap : Bool
    }


months : List Season -> List MonthlyValue -> List Month
months heatingSeasons monthlyValues =
    let
        powers : Dict Int Int
        powers =
            monthlyValues
                |> List.filterMap
                    (\v ->
                        parseDateToRataDie v.date
                            |> Maybe.map (\rd -> ( indexOf rd, v.highTariffPower + v.lowTariffPower ))
                    )
                |> Dict.fromList

        days =
            List.concatMap .days heatingSeasons

        latest =
            List.Extra.last days |> Maybe.map .rataDie |> Maybe.withDefault 0
    in
    days
        |> List.Extra.groupWhile (\a b -> indexOf a.rataDie == indexOf b.rataDie)
        |> List.map (\( first, rest ) -> toMonth powers latest first (first :: rest))


indexOf : Int -> Int
indexOf rataDie =
    let
        { year, month } =
            fromRataDie rataDie
    in
    monthIndex year month


toMonth : Dict Int Int -> Int -> SeasonDay -> List SeasonDay -> Month
toMonth powers latest first days =
    let
        { year, month } =
            fromRataDie first.rataDie

        index =
            monthIndex year month

        firstDay =
            toRataDie year month 1

        lastDay =
            if month == 12 then
                firstDay + 30

            else
                toRataDie year (month + 1) 1 - 1

        isRunning =
            firstDay <= latest && latest < lastDay
    in
    { index = index
    , year = year
    , month = month
    , days = List.length days
    , degreeDays = List.sum (List.map .value days)
    , hasAllDays = List.length days == min latest lastDay - firstDay + 1
    , until =
        if isRunning then
            Just latest

        else
            Nothing
    , power = Dict.get index powers
    , afterGap = Dict.member index powers && not (Dict.member (index - 1) powers)
    }


comparablePower : Month -> Maybe Float
comparablePower month =
    if month.hasAllDays && month.until == Nothing && not month.afterGap then
        Maybe.map toFloat month.power

    else
        Nothing


type alias Fit =
    { base : Float
    , perDegreeDay : Float
    , spread : Float
    , months : Int
    }


fit : List Month -> Maybe Fit
fit list =
    let
        comparable =
            list |> List.filterMap (\month -> comparablePower month |> Maybe.map (Tuple.pair month))

        points =
            comparable
                |> List.map (\( month, kwh ) -> ( month.degreeDays / toFloat month.days, kwh / toFloat month.days ))

        slope ( ( x1, y1 ), ( x2, y2 ) ) =
            if x1 == x2 then
                Nothing

            else
                Just ((y2 - y1) / (x2 - x1))

        toFit perDegreeDay =
            points
                |> List.map (\( x, y ) -> y - perDegreeDay * x)
                |> median
                |> Maybe.map (\base -> withSpread { base = base, perDegreeDay = perDegreeDay, spread = 0, months = List.length points })

        withSpread result =
            { result
                | spread =
                    comparable
                        |> List.map (\( month, kwh ) -> abs (kwh - expected result month))
                        |> median
                        |> Maybe.withDefault 0
            }
    in
    if List.length points < minMonths then
        Nothing

    else
        List.Extra.uniquePairs points
            |> List.filterMap slope
            |> median
            |> Maybe.andThen toFit


median : List Float -> Maybe Float
median values =
    let
        middle =
            List.length values - 1

        upper =
            List.drop (middle // 2) (List.sort values)
    in
    case ( upper, modBy 2 middle ) of
        ( a :: _, 0 ) ->
            Just a

        ( a :: b :: _, _ ) ->
            Just ((a + b) / 2)

        _ ->
            Nothing


expected : { f | base : Float, perDegreeDay : Float } -> { a | days : Int, degreeDays : Float } -> Float
expected { base, perDegreeDay } { days, degreeDays } =
    base * toFloat days + perDegreeDay * degreeDays


type alias Comparison =
    { month : Int
    , degreeDays : Maybe Float
    , power : Maybe Float
    , expected : Maybe Float
    , isUnusual : Bool
    , until : Maybe Int
    }


type alias Totals =
    { power : Float
    , expected : Float
    , months : Int
    }


type alias Analysis =
    { comparisons : List Comparison
    , fit : Maybe Fit
    , isNewDevice : Bool
    , totals : Maybe Totals
    , oldDevice : Maybe Totals
    , season : List Month
    , sameDevice : List Month
    , otherDevice : List Month
    , gaps : List Month
    }


analyse : Maybe Int -> Int -> List Month -> Maybe Analysis
analyse replacement seasonYear allMonths =
    let
        isInSeason month =
            DegreeDays.seasonYear Heating (toRataDie month.year month.month 1) == seasonYear

        isNew month =
            replacement |> Maybe.map (\first -> month.index >= first) |> Maybe.withDefault True

        ( season, others ) =
            List.partition isInSeason allMonths

        ( othersNew, othersOld ) =
            List.partition isNew others

        fitNew =
            fit othersNew

        fitOld =
            fit othersOld

        fitLastOld =
            allMonths
                |> List.filter (\m -> not (isNew m) && comparablePower m /= Nothing)
                |> List.reverse
                |> List.take oldDeviceMonths
                |> fit

        fitFor month =
            if isNew month then
                fitNew

            else
                fitOld

        isNewDevice =
            List.Extra.last season |> Maybe.map isNew |> Maybe.withDefault True

        compareMonth month =
            { month = month.month
            , degreeDays = Just month.degreeDays
            , power =
                if month.afterGap || month.until /= Nothing then
                    Nothing

                else
                    Maybe.map toFloat month.power
            , expected =
                if month.hasAllDays then
                    fitFor month |> Maybe.map (\f -> expected f month)

                else
                    Nothing
            , isUnusual =
                Maybe.map2 (isFarOff month) (comparablePower month) (fitFor month)
                    |> Maybe.withDefault False
            , until = month.until
            }

        empty month =
            { month = month, degreeDays = Nothing, power = Nothing, expected = Nothing, isUnusual = False, until = Nothing }

        toComparison month =
            List.Extra.find (\m -> m.month == month) season
                |> Maybe.map compareMonth
                |> Maybe.withDefault (empty month)
    in
    if List.all (\m -> m.power == Nothing) allMonths then
        Nothing

    else
        Just
            { comparisons = DegreeDays.monthStarts Heating |> List.map (Tuple.first >> toComparison)
            , fit =
                if isNewDevice then
                    fitNew

                else
                    fitOld
            , isNewDevice = isNewDevice
            , totals = totals fitFor season
            , oldDevice = totals (always fitLastOld) (List.filter isNew season)
            , season = season
            , sameDevice = List.filter (\m -> isNew m == isNewDevice) others
            , otherDevice = List.filter (\m -> isNew m /= isNewDevice) others
            , gaps = List.filter .afterGap season
            }


totals : (Month -> Maybe Fit) -> List Month -> Maybe Totals
totals fitFor list =
    let
        pairs =
            list
                |> List.filterMap
                    (\month ->
                        Maybe.map2 (\kwh f -> ( kwh, expected f month ))
                            (comparablePower month)
                            (fitFor month)
                    )
    in
    if List.isEmpty pairs then
        Nothing

    else
        Just
            { power = List.sum (List.map Tuple.first pairs)
            , expected = List.sum (List.map Tuple.second pairs)
            , months = List.length pairs
            }


isFarOff : Month -> Float -> Fit -> Bool
isFarOff month power result =
    abs (power - expected result month) > max 2 (3 * result.spread)
