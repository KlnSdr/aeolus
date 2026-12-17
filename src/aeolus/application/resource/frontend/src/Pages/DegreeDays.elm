module Pages.DegreeDays exposing (Model, Msg, init, subscriptions, update, view)

import CommonStyles exposing (buttonStyle)
import Components.DegreeDaysChart as Chart
import Components.HeatPumpChart as HeatPumpChart
import Constants exposing (intToMonth)
import Css exposing (Style, auto, backgroundColor, bolder, border3, borderBottom3, borderCollapse, center, collapse, color, displayFlex, fontSize, fontWeight, hex, hover, justifyContent, margin2, marginTop, maxWidth, padding, padding2, pct, property, px, rem, right, solid, textAlign, width, zero)
import Css.Media as Media exposing (only, screen, withMedia)
import Dates exposing (formatRataDie, formatRataDieWithYear)
import DegreeDays exposing (Analysis, Convention, Mode(..), Month, Season, seasonLabel)
import HeatPump
import Html.Styled exposing (Html, a, button, div, h2, label, option, p, select, table, td, text, th, tr)
import Html.Styled.Attributes exposing (css, href, selected, value)
import Html.Styled.Events exposing (onClick, onInput)
import Html.Styled.Lazy exposing (lazy2, lazy3, lazy4)
import Http
import List.Extra
import Messages exposing (Message, getAllMessages)
import MonthlyValues exposing (MonthlyValue)
import Ports
import Readings exposing (Reading)
import RemoteData exposing (RemoteData(..), WebData)
import Round
import String exposing (fromInt)
import Users exposing (User)


{-| `selectedSeason` and `comparedSeason` are only set once the user picked one;
by default the latest season is compared with the one before.

`replacement` is the first month with the new heat pump. Every user picks their own,
it is kept in the browser.

-}
type alias Model =
    { user : WebData User
    , messages : WebData (List Message)
    , readings : WebData (List Reading)
    , monthlyValues : WebData (List MonthlyValue)
    , mode : Mode
    , convention : Convention
    , selectedSeason : Maybe Int
    , comparedSeason : Maybe Int
    , seasons : List Season
    , analysis : Maybe Analysis
    , comparison : Maybe Season
    , chart : Chart.Model
    , replacement : Maybe Int
    , heatPumpMonths : List HeatPump.Month
    , heatPump : Maybe HeatPump.Analysis
    , heatPumpChart : HeatPumpChart.Model
    }


init : ( Model, Cmd Msg )
init =
    ( { user = Loading
      , messages = NotAsked
      , readings = Loading
      , monthlyValues = Loading
      , mode = Heating
      , convention = DegreeDays.defaultConvention Heating
      , selectedSeason = Nothing
      , comparedSeason = Nothing
      , seasons = []
      , analysis = Nothing
      , comparison = Nothing
      , chart = Chart.init
      , replacement = Nothing
      , heatPumpMonths = []
      , heatPump = Nothing
      , heatPumpChart = HeatPumpChart.init
      }
    , Users.info UserResponded
    )


type Msg
    = UserResponded (Result Http.Error User)
    | MessagesResponse (Result Http.Error (List Message))
    | ReadingsResponse (Result Http.Error (List Reading))
    | MonthlyValuesResponse (Result Http.Error (List MonthlyValue))
    | ModeSelected Mode
    | ConventionSelected String
    | SeasonSelected String
    | ComparisonSelected String
    | ChartMsg Chart.Msg
    | ReplacementSelected String
    | SettingLoaded Ports.Setting
    | HeatPumpChartMsg HeatPumpChart.Msg


update : Msg -> Model -> ( Model, Cmd Msg )
update msg model =
    case msg of
        UserResponded result ->
            ( Users.handleResponse result model
            , Cmd.batch
                [ getAllMessages MessagesResponse
                , result |> Result.map (replacementKey >> Ports.loadSetting) |> Result.withDefault Cmd.none
                ]
            )

        MessagesResponse result ->
            ( { model | messages = RemoteData.fromResult result }
            , Cmd.batch [ Readings.all ReadingsResponse, MonthlyValues.getAll MonthlyValuesResponse ]
            )

        ReadingsResponse result ->
            ( calculate { model | readings = RemoteData.fromResult result }, Cmd.none )

        MonthlyValuesResponse result ->
            ( calculate { model | monthlyValues = RemoteData.fromResult result }, Cmd.none )

        ModeSelected mode ->
            ( calculate
                { model
                    | mode = mode
                    , convention = DegreeDays.defaultConvention mode
                    , selectedSeason = Nothing
                    , comparedSeason = Nothing
                }
            , Cmd.none
            )

        ConventionSelected name ->
            ( DegreeDays.conventions model.mode
                |> List.Extra.find (\c -> c.label == name)
                |> Maybe.map (\convention -> calculate { model | convention = convention })
                |> Maybe.withDefault model
            , Cmd.none
            )

        SeasonSelected year ->
            ( calculate { model | selectedSeason = String.toInt year, comparedSeason = Nothing }, Cmd.none )

        ComparisonSelected year ->
            ( calculate { model | comparedSeason = String.toInt year }, Cmd.none )

        ChartMsg subMsg ->
            ( { model | chart = Chart.update subMsg model.chart }, Cmd.none )

        ReplacementSelected index ->
            let
                replacement =
                    String.toInt index
            in
            ( calculate { model | replacement = replacement }
            , case Users.userOf model of
                Just user ->
                    Ports.saveSetting { key = replacementKey user, value = Maybe.map HeatPump.monthToString replacement }

                Nothing ->
                    Cmd.none
            )

        SettingLoaded { key, value } ->
            if Just key == Maybe.map replacementKey (Users.userOf model) then
                ( calculate { model | replacement = Maybe.andThen HeatPump.monthFromString value }, Cmd.none )

            else
                ( model, Cmd.none )

        HeatPumpChartMsg subMsg ->
            ( { model | heatPumpChart = HeatPumpChart.update subMsg model.heatPumpChart }, Cmd.none )


subscriptions : Sub Msg
subscriptions =
    Ports.settingLoaded SettingLoaded


{-| With the user, because several people may use the same browser.
-}
replacementKey : User -> String
replacementKey user =
    "aeolus.heatPumpReplacement." ++ user.id


{-| Kept in the model, so that hovering the chart does not recalculate it.
-}
calculate : Model -> Model
calculate model =
    let
        seasons =
            model.readings
                |> RemoteData.withDefault []
                |> DegreeDays.seasons model.mode model.convention

        find year =
            List.Extra.find (\s -> s.year == year) seasons

        season =
            case model.selectedSeason of
                Just year ->
                    find year

                Nothing ->
                    List.Extra.last seasons

        comparison =
            season
                |> Maybe.andThen
                    (\s -> find (model.comparedSeason |> Maybe.withDefault (s.year - 1)))

        -- the power is only compared with the heating degree days
        heatPumpMonths =
            case model.mode of
                Heating ->
                    model.monthlyValues |> RemoteData.withDefault [] |> HeatPump.months seasons

                Cooling ->
                    []
    in
    { model
        | seasons = seasons
        , comparison = comparison
        , analysis = season |> Maybe.andThen (DegreeDays.analyse model.mode seasons comparison)
        , chart = Chart.init
        , heatPumpMonths = heatPumpMonths
        , heatPump = season |> Maybe.andThen (\s -> HeatPump.analyse model.replacement s.year heatPumpMonths)
        , heatPumpChart = HeatPumpChart.init
    }



-- VIEW


view : Model -> List (Html Msg)
view model =
    [ div
        [ css
            [ width (pct 60)
            , maxWidth (px 1100)
            , margin2 (px 50) auto
            , textAlign center
            , withMedia [ only screen [ Media.maxWidth (px 1400) ] ] [ width (pct 90) ]
            , withMedia [ only screen [ Media.maxWidth (px 800) ] ] [ width (pct 95) ]
            ]
        ]
        (case ( model.readings, model.analysis ) of
            ( Success _, Just analysis ) ->
                viewControls model analysis :: viewAnalysis model analysis

            ( Success _, Nothing ) ->
                [ p [] [ text "Noch keine Messwerte vorhanden." ] ]

            ( Failure _, _ ) ->
                [ p [] [ text "Fehler beim Laden der Messwerte." ] ]

            _ ->
                [ p [] [ text "Lade Messwerte..." ] ]
        )
    ]


viewControls : Model -> Analysis -> Html Msg
viewControls model analysis =
    let
        modeButton mode name =
            button
                [ css
                    (if model.mode == mode then
                        activeButtonStyle

                     else
                        inactiveButtonStyle
                    )
                , onClick (ModeSelected mode)
                ]
                [ text name ]

        seasonOption current season =
            option [ value (fromInt season.year), selected (Just season.year == current) ]
                [ text (seasonLabel model.mode season.year) ]

        newestFirst =
            List.reverse model.seasons
    in
    div
        [ css
            [ displayFlex
            , property "flex-wrap" "wrap"
            , property "gap" "10px 20px"
            , justifyContent center
            ]
        ]
        [ div []
            [ modeButton Heating "Heizgradtage"
            , modeButton Cooling "Kühlgradtage"
            ]
        , label []
            [ text "Berechnung "
            , select [ onInput ConventionSelected ]
                (DegreeDays.conventions model.mode
                    |> List.map (\c -> option [ value c.label, selected (c == model.convention) ] [ text c.label ])
                )
            ]
        , label []
            [ text (seasonNoun model.mode ++ " ")
            , select [ onInput SeasonSelected ]
                (List.map (seasonOption (Just analysis.season.year)) newestFirst)
            ]
        , case model.comparison of
            Just comparison ->
                label []
                    [ text "vergleichen mit "
                    , select [ onInput ComparisonSelected ]
                        (newestFirst
                            |> List.filter (\s -> s.year /= analysis.season.year)
                            |> List.map (seasonOption (Just comparison.year))
                        )
                    ]

            Nothing ->
                text ""
        ]


viewAnalysis : Model -> Analysis -> List (Html Msg)
viewAnalysis model analysis =
    let
        comparisonLabel =
            model.comparison |> Maybe.map (.year >> seasonLabel model.mode)
    in
    [ lazy3 viewSummary model.mode model.comparison analysis
    , h2 [ css headingStyle ] [ text "Verlauf (aufsummiert, in Kd)" ]
    , Html.Styled.map ChartMsg
        (Chart.viewRunningTotals
            { rows = analysis.rows
            , monthStarts = DegreeDays.monthStarts model.mode
            , currentLabel = seasonLabel model.mode analysis.season.year
            , comparisonLabel = comparisonLabel
            , format = formatSum model.mode
            }
            model.chart
        )
    , lazy2 viewMonths model.mode analysis
    , lazy4 viewSeasons model.mode model.seasons model.comparison analysis
    , viewHeatPump model analysis.season
    ]


viewSummary : Mode -> Maybe Season -> Analysis -> Html msg
viewSummary mode comparison analysis =
    let
        until =
            "bis " ++ formatRataDie analysis.latestDay.rataDie ++ "."

        kd value =
            formatSum mode value ++ " Kd"
    in
    div []
        [ div
            [ css
                [ property "display" "grid"
                , property "grid-template-columns" "repeat(auto-fit, minmax(min(100%, 11rem), 1fr))"
                , property "gap" "10px"
                , marginTop (px 30)
                ]
            ]
            (List.filterMap identity
                [ Just
                    (tile (seasonNoun mode ++ " " ++ seasonLabel mode analysis.season.year)
                        (kd analysis.season.total)
                        [ until ]
                    )
                , analysis.average
                    |> Maybe.map
                        (\average ->
                            tile "Durchschnitt"
                                (kd average)
                                (until :: deviation analysis.season.total average)
                        )
                , Maybe.map2
                    (\name total -> tile name (kd total) (until :: deviation analysis.season.total total))
                    (Maybe.map (.year >> seasonLabel mode) comparison)
                    analysis.comparison
                , Just
                    (tile ("Letzter Tag (" ++ formatRataDie analysis.latestDay.rataDie ++ ".)")
                        (Round.round 1 analysis.latestDay.value ++ " Kd")
                        [ "bei " ++ Round.round 1 analysis.latestDay.temperature ++ " °C" ]
                    )
                ]
            )
        , p [ css noteStyle ]
            [ text
                ("Stand: "
                    ++ formatRataDieWithYear analysis.latestDay.rataDie
                    ++ ". "
                    ++ (if analysis.season.complete then
                            ""

                        else
                            "Der Tageswert (24-h-Mittel) wird um 19:30 Uhr importiert. "
                       )
                    ++ referenceNote mode analysis.references
                )
            ]
        , div []
            (List.filterMap identity [ Just analysis.season, comparison ]
                |> List.filter (\season -> season.missing > 0)
                |> List.map (missingNote mode)
            )
        ]


missingNote : Mode -> Season -> Html msg
missingNote mode season =
    p [ css (color (hex "#b00020") :: noteStyle) ]
        [ text
            (seasonLabel mode season.year
                ++ ": "
                ++ (if season.missing == 1 then
                        "1 Tag"

                    else
                        fromInt season.missing ++ " Tage"
                   )
                ++ " ohne Messwert, die Summe kann daher zu niedrig sein. "
            )
        , a [ href "/dataquality" ] [ text "Datenqualität prüfen" ]
        ]


referenceNote : Mode -> List Season -> String
referenceNote mode references =
    case ( List.head references, List.Extra.last references ) of
        ( Just first, Just last ) ->
            "Durchschnitt, Minimum und Maximum aus "
                ++ fromInt (List.length references)
                ++ " anderen vollständigen "
                ++ (case mode of
                        Heating ->
                            "Heizperioden"

                        Cooling ->
                            "Jahren"
                   )
                ++ " ("
                ++ seasonLabel mode first.year
                ++ " bis "
                ++ seasonLabel mode last.year
                ++ ", höchstens "
                ++ fromInt DegreeDays.maxMissingDays
                ++ " fehlende Tage)."

        _ ->
            "Für einen Durchschnitt fehlen noch vollständige Vergleichsjahre."


{-| How far the season is from a reference value, e.g. "Abweichung -6 %".
-}
deviation : Float -> Float -> List String
deviation total reference =
    if reference <= 0 then
        []

    else
        let
            percent =
                round ((total / reference - 1) * 100)
        in
        [ "Abweichung "
            ++ (if percent > 0 then
                    "+"

                else
                    ""
               )
            ++ fromInt percent
            ++ "\u{00A0}%"
        ]


tile : String -> String -> List String -> Html msg
tile heading number details =
    div [ css [ border3 (px 2) solid (hex "#00008b"), padding (px 10) ] ]
        (div [] [ text heading ]
            :: div [ css [ fontSize (rem 1.8), fontWeight bolder, margin2 (px 4) zero ] ] [ text number ]
            :: List.map (\detail -> div [ css [ fontSize (px 14) ] ] [ text detail ]) details
        )


viewMonths : Mode -> Analysis -> Html msg
viewMonths mode analysis =
    let
        currentLabel =
            seasonLabel mode analysis.season.year
    in
    div []
        [ h2 [ css headingStyle ] [ text "Monate (in Kd)" ]
        , Chart.monthlyBars currentLabel analysis.months
        , case List.Extra.findMap .until analysis.months of
            Just until ->
                p [ css noteStyle ]
                    [ text ("* bis " ++ formatRataDie until ++ "., auch im Durchschnitt") ]

            Nothing ->
                text ""
        , table
            [ css
                [ borderCollapse collapse
                , margin2 (px 20) auto
                , withMedia [ only screen [ Media.maxWidth (px 500) ] ] [ fontSize (px 14) ]
                ]
            ]
            (tr []
                [ th [ css (cellStyle ++ [ textAlign Css.left ]) ] [ text "Monat" ]
                , th [ css cellStyle ] [ text currentLabel ]
                , th [ css cellStyle ] [ text "Durchschnitt" ]
                , th [ css cellStyle ] [ text "Differenz" ]
                ]
                :: List.map (monthRow mode) analysis.months
            )
        ]


monthRow : Mode -> Month -> Html msg
monthRow mode month =
    let
        cell content =
            td [ css cellStyle ] [ text (content |> Maybe.withDefault "–") ]

        -- from the rounded sums, so that the row adds up for the reader
        difference current average =
            let
                value =
                    roundSum mode current - roundSum mode average
            in
            (if value > 0 then
                "+"

             else
                ""
            )
                ++ formatSum mode value
    in
    tr []
        [ td [ css (cellStyle ++ [ textAlign Css.left ]) ]
            [ text
                (intToMonth (month.month - 1)
                    ++ (if month.until == Nothing then
                            ""

                        else
                            "*"
                       )
                )
            ]
        , cell (month.current |> Maybe.map (formatSum mode))
        , cell (month.average |> Maybe.map (formatSum mode))
        , cell (Maybe.map2 difference month.current month.average)
        ]


viewSeasons : Mode -> List Season -> Maybe Season -> Analysis -> Html msg
viewSeasons mode seasons comparison analysis =
    let
        complete =
            List.filter .complete seasons

        count =
            List.length complete

        -- there is no room for all labels, but the latest one always gets its own
        axisLabel index year =
            if count > 14 && modBy 2 (count - 1 - index) == 1 then
                ""

            else
                seasonLabel mode year

        toItem index season =
            { label = axisLabel index season.year
            , total = season.total
            , color =
                if season.year == analysis.season.year then
                    Just Chart.currentColor

                else if Just season.year == Maybe.map .year comparison then
                    Just Chart.comparisonColor

                else
                    Nothing
            }
    in
    if List.isEmpty complete then
        text ""

    else
        div []
            [ h2 [ css headingStyle ]
                [ text
                    (case mode of
                        Heating ->
                            "Vollständige Heizperioden (Juli bis Juni, in Kd)"

                        Cooling ->
                            "Vollständige Jahre (in Kd)"
                    )
                ]
            , Chart.seasonBars
                { format = formatSum mode
                , average = Just (List.sum (List.map .total complete) / toFloat count)
                }
                (List.indexedMap toItem complete)
            , p [ css noteStyle ] [ text "Gestrichelt: Durchschnitt aller vollständigen Zeiträume" ]
            ]


viewHeatPump : Model -> Season -> Html Msg
viewHeatPump model season =
    case ( model.mode, model.monthlyValues, model.heatPump ) of
        ( Heating, Failure _, _ ) ->
            p [] [ text "Fehler beim Laden der Monatswerte." ]

        ( Heating, _, Just heatPump ) ->
            let
                label =
                    seasonLabel Heating season.year
            in
            div []
                [ h2 [ css headingStyle ] [ text "Wärmepumpe: Strom und Wetter" ]
                , lazy2 viewReplacementSelect model.replacement model.heatPumpMonths
                , lazy2 viewHeatPumpSummary label heatPump
                , Html.Styled.map HeatPumpChartMsg
                    (HeatPumpChart.viewWeather
                        { seasonLabel = label
                        , sameLabel =
                            if model.replacement == Nothing then
                                "Andere Monate"

                            else if heatPump.isNewDevice then
                                "Neue Wärmepumpe"

                            else
                                "Alte Wärmepumpe"
                        , otherLabel =
                            if heatPump.isNewDevice then
                                "Alte Wärmepumpe"

                            else
                                "Neue Wärmepumpe"
                        }
                        heatPump
                        model.heatPumpChart
                    )
                , p [ css noteStyle ] [ text "Ein Punkt ist ein Monat: waagerecht die Heizgradtage (Kd), senkrecht der Strom (kWh)" ]
                , lazy2 viewHeatPumpMonths label heatPump
                ]

        _ ->
            text ""


viewReplacementSelect : Maybe Int -> List HeatPump.Month -> Html Msg
viewReplacementSelect replacement months =
    let
        monthOption month =
            option [ value (fromInt month.index), selected (Just month.index == replacement) ]
                [ text (intToMonth (month.month - 1) ++ " " ++ fromInt month.year) ]
    in
    div []
        [ label []
            [ text "Neue Wärmepumpe ab "
            , select [ onInput ReplacementSelected ]
                (option [ value "none", selected (replacement == Nothing) ] [ text "nicht ersetzt" ]
                    :: (months |> List.filter (\m -> m.power /= Nothing) |> List.reverse |> List.map monthOption)
                )
            ]
        , if replacement == Nothing then
            p [ css noteStyle ]
                [ text "Wurde die Wärmepumpe ersetzt? Dann hier den ersten Monat mit der neuen auswählen, damit alte und neue getrennt verglichen werden. Die Auswahl wird in diesem Browser gespeichert." ]

          else
            text ""
        ]


viewHeatPumpSummary : String -> HeatPump.Analysis -> Html msg
viewHeatPumpSummary label heatPump =
    let
        kwh number =
            fromInt (round number) ++ " kWh"

        monthCount count =
            if count == 1 then
                "1 Monat"

            else
                fromInt count ++ " Monate"
    in
    div []
        [ div
            [ css
                [ property "display" "grid"
                , property "grid-template-columns" "repeat(auto-fit, minmax(min(100%, 11rem), 1fr))"
                , property "gap" "10px"
                , marginTop (px 20)
                ]
            ]
            (List.filterMap identity
                [ heatPump.totals
                    |> Maybe.map (\t -> tile ("Verbrauch " ++ label) (kwh t.power) [ monthCount t.months ])
                , heatPump.totals
                    |> Maybe.map (\t -> tile "Erwartet" (kwh t.expected) (deviation t.power t.expected))
                , heatPump.oldDevice
                    |> Maybe.map
                        (\t ->
                            tile "Mit der alten Wärmepumpe"
                                (kwh t.expected)
                                ((if Just t.months == Maybe.map .months heatPump.totals then
                                    "bei gleichem Wetter"

                                  else
                                    "nur die " ++ monthCount t.months ++ " seit dem Tausch"
                                 )
                                    :: deviation t.power t.expected
                                )
                        )
                , heatPump.fit
                    |> Maybe.map
                        (\fit ->
                            tile "Je Heizgradtag"
                                (Round.round 2 fit.perDegreeDay ++ " kWh")
                                [ "plus " ++ Round.round 1 fit.base ++ " kWh pro Tag" ]
                        )
                ]
            )
        , p [ css noteStyle ]
            [ text
                (case heatPump.fit of
                    Just fit ->
                        "Erwartet wird ein fester Verbrauch pro Tag (Warmwasser, Bereitschaft) plus ein Verbrauch je Heizgradtag, berechnet aus "
                            ++ fromInt fit.months
                            ++ " Monaten anderer Heizperioden mit derselben Wärmepumpe."

                    Nothing ->
                        "Für einen Erwartungswert fehlen noch Monate aus anderen Heizperioden mit derselben Wärmepumpe."
                )
            ]
        , div [] (List.map gapNote heatPump.gaps)
        ]


gapNote : HeatPump.Month -> Html msg
gapNote month =
    p [ css (color (hex "#b00020") :: noteStyle) ]
        [ text
            (intToMonth (month.month - 1)
                ++ " "
                ++ fromInt month.year
                ++ " wird nicht verglichen: Der Wert des Vormonats fehlt, der Eintrag kann daher mehrere Monate enthalten."
            )
        ]


viewHeatPumpMonths : String -> HeatPump.Analysis -> Html msg
viewHeatPumpMonths label heatPump =
    div []
        [ h2 [ css headingStyle ] [ text "Verbrauch und Erwartung (in kWh)" ]
        , HeatPumpChart.monthlyBars label heatPump.comparisons
        , case List.Extra.findMap .until heatPump.comparisons of
            Just until ->
                p [ css noteStyle ]
                    [ text ("* Erwartung bis " ++ formatRataDie until ++ "., der Verbrauch folgt nach Monatsende") ]

            Nothing ->
                text ""
        , table
            [ css
                [ borderCollapse collapse
                , margin2 (px 20) auto
                , withMedia [ only screen [ Media.maxWidth (px 500) ] ] [ fontSize (px 14) ]
                ]
            ]
            (tr []
                [ th [ css (cellStyle ++ [ textAlign Css.left ]) ] [ text "Monat" ]
                , th [ css cellStyle ] [ text "Kd" ]
                , th [ css cellStyle ] [ text "Verbrauch" ]
                , th [ css cellStyle ] [ text "Erwartet" ]
                , th [ css cellStyle ] [ text "Differenz" ]
                ]
                :: List.map heatPumpRow heatPump.comparisons
            )
        , p [ css noteStyle ]
            [ text "▲▼ ungewöhnlich: mehr als dreimal so weit von der Erwartung entfernt wie ein typischer Monat" ]
        ]


heatPumpRow : HeatPump.Comparison -> Html msg
heatPumpRow comparison =
    let
        cell content =
            td [ css cellStyle ] [ text (content |> Maybe.map (round >> fromInt) |> Maybe.withDefault "–") ]

        -- from the rounded values, so that the row adds up for the reader
        difference power expected =
            let
                number =
                    round power - round expected

                sign =
                    if number > 0 then
                        "+"

                    else
                        ""
            in
            if comparison.isUnusual then
                td [ css (fontWeight bolder :: color (hex "#b00020") :: cellStyle) ]
                    [ text
                        ((if number > 0 then
                            "▲ "

                          else
                            "▼ "
                         )
                            ++ sign
                            ++ fromInt number
                        )
                    ]

            else
                td [ css cellStyle ] [ text (sign ++ fromInt number) ]
    in
    tr []
        [ td [ css (cellStyle ++ [ textAlign Css.left ]) ]
            [ text
                (intToMonth (comparison.month - 1)
                    ++ (if comparison.until == Nothing then
                            ""

                        else
                            "*"
                       )
                )
            ]
        , cell comparison.degreeDays
        , cell comparison.power
        , cell comparison.expected
        , Maybe.map2 difference comparison.power comparison.expected
            |> Maybe.withDefault (td [ css cellStyle ] [ text "–" ])
        ]


roundSum : Mode -> Float -> Float
roundSum mode value =
    case mode of
        Heating ->
            toFloat (round value)

        Cooling ->
            Round.roundNum 1 value


seasonNoun : Mode -> String
seasonNoun mode =
    case mode of
        Heating ->
            "Heizperiode"

        Cooling ->
            "Jahr"


{-| Cooling sums are small, they would lose too much without a decimal.
-}
formatSum : Mode -> Float -> String
formatSum mode value =
    case mode of
        Heating ->
            fromInt (round value)

        Cooling ->
            Round.round 1 value


{-| Keeps its colors on hover: inverted, it would look like the inactive one.
-}
activeButtonStyle : List Style
activeButtonStyle =
    buttonStyle ++ [ hover [ backgroundColor (hex "#00008b"), color (hex "#f9f9f9") ] ]


inactiveButtonStyle : List Style
inactiveButtonStyle =
    buttonStyle
        ++ [ backgroundColor (hex "#f9f9f9")
           , color (hex "#00008b")
           , hover [ backgroundColor (hex "#00008b"), color (hex "#f9f9f9") ]
           ]


headingStyle : List Style
headingStyle =
    [ marginTop (px 45) ]


noteStyle : List Style
noteStyle =
    [ fontSize (px 14), margin2 (px 12) zero ]


cellStyle : List Style
cellStyle =
    [ padding2 (px 4) (px 6)
    , textAlign right
    , borderBottom3 (px 1) solid (hex "#dddddd")
    ]
