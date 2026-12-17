module Components.HeatPumpChart exposing (Model, Msg, init, monthlyBars, update, viewWeather)

import Chart as C
import Chart.Attributes as CA
import Chart.Events as CE
import Chart.Item as CI
import Components.ChartContainer as ChartContainer
import Components.ChartLegend as ChartLegend exposing (Swatch(..))
import Components.DegreeDaysChart exposing (averageColor, axes, barChart, currentColor, margin, otherColor, shortMonth)
import Constants exposing (intToMonth)
import HeatPump exposing (Analysis, Comparison, Month)
import Html
import Html.Styled exposing (Html, div, fromUnstyled)


otherDeviceColor : String
otherDeviceColor =
    "#f4a582"


type alias Model =
    { hovering : List (CI.One Point CI.Dot) }


init : Model
init =
    { hovering = [] }


type Msg
    = OnHover (List (CI.One Point CI.Dot))


update : Msg -> Model -> Model
update (OnHover hovering) model =
    { model | hovering = hovering }


type alias Point =
    { label : String
    , degreeDays : Float
    , power : Float
    }


toPoints : List Month -> List Point
toPoints =
    List.filterMap
        (\month ->
            if month.hasAllDays && month.until == Nothing && not month.afterGap then
                month.power
                    |> Maybe.map
                        (\power ->
                            { label = intToMonth (month.month - 1) ++ " " ++ String.fromInt month.year
                            , degreeDays = month.degreeDays
                            , power = toFloat power
                            }
                        )

            else
                Nothing
        )


viewWeather : { seasonLabel : String, sameLabel : String, otherLabel : String } -> Analysis -> Model -> Html Msg
viewWeather labels analysis model =
    let
        season =
            toPoints analysis.season

        same =
            toPoints analysis.sameDevice

        other =
            toPoints analysis.otherDevice

        dots color size points =
            C.series .degreeDays
                [ C.scatter .power [ CA.circle, CA.color color, CA.size size, CA.borderWidth 0 ] ]
                points

        widest =
            (season ++ same ++ other) |> List.map .degreeDays |> List.maximum |> Maybe.withDefault 0

        line fit =
            C.line
                [ CA.x1 0
                , CA.x2 widest
                , CA.y1 (HeatPump.expected fit { days = 30, degreeDays = 0 })
                , CA.y2 (HeatPump.expected fit { days = 30, degreeDays = widest })
                , CA.color averageColor
                , CA.dashed [ 6, 4 ]
                , CA.width 2
                ]

        tooltip point =
            [ Html.b [] [ Html.text point.label ]
            , Html.div [] [ Html.text (String.fromInt (round point.degreeDays) ++ " Kd") ]
            , Html.div [] [ Html.text (String.fromInt (round point.power) ++ " kWh") ]
            ]

        hover =
            C.each (List.take 1 model.hovering) <|
                \_ item -> [ C.tooltip item [ CA.onLeftOrRight ] [] (tooltip (CI.getData item)) ]

        legendFor points swatch =
            if List.isEmpty points then
                []

            else
                [ swatch ]
    in
    div []
        [ ChartContainer.view
            [ fromUnstyled
                (C.chart
                    [ CA.height 450
                    , CA.width 800
                    , CA.margin margin
                    , CA.padding { top = 10, bottom = 0, left = 10, right = 10 }
                    , CA.range [ CA.lowest 0 CA.exactly ]
                    , CA.domain [ CA.lowest 0 CA.exactly ]
                    , CE.onMouseMove OnHover (CE.getNearest CI.dots)
                    , CE.onMouseLeave (OnHover [])
                    ]
                    (axes
                        ++ [ C.xLabels [ CA.pinned .min, CA.color "black" ]
                           , dots otherDeviceColor 18 other
                           , dots otherColor 30 same
                           ]
                        ++ (analysis.fit |> Maybe.map (line >> List.singleton) |> Maybe.withDefault [])
                        ++ [ dots currentColor 50 season, hover ]
                    )
                )
            ]
        , ChartLegend.view
            (List.concat
                [ legendFor season ( Area, currentColor, labels.seasonLabel )
                , legendFor same ( Area, otherColor, labels.sameLabel )
                , legendFor other ( Area, otherDeviceColor, labels.otherLabel )
                , case analysis.fit of
                    Just _ ->
                        [ ( Dashed, averageColor, "Erwartet (bei 30 Tagen)" ) ]

                    Nothing ->
                        []
                ]
            )
        ]


monthlyBars : String -> List Comparison -> Html msg
monthlyBars seasonLabel comparisons =
    let
        label comparison =
            shortMonth comparison.month
                ++ (if comparison.until == Nothing then
                        ""

                    else
                        "*"
                   )
    in
    div []
        [ barChart
            [ C.bars [ CA.margin 0.12, CA.spacing 0.04 ]
                [ C.barMaybe .power [ CA.color currentColor ]
                , C.barMaybe .expected [ CA.color otherColor ]
                ]
                comparisons
            , C.binLabels label [ CA.moveDown 18, CA.color "black" ]
            ]
        , ChartLegend.view
            [ ( Area, currentColor, seasonLabel )
            , ( Area, otherColor, "Erwartet" )
            ]
        ]
