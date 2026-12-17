module Components.DegreeDaysChart exposing (Model, Msg, averageColor, axes, barChart, comparisonColor, currentColor, init, margin, monthlyBars, otherColor, seasonBars, shortMonth, update, viewRunningTotals)

{-| The charts of the degree days page. A season keeps its color in all of them.
-}

import Chart as C
import Chart.Attributes as CA
import Chart.Events as CE
import Chart.Item as CI
import Components.ChartContainer as ChartContainer
import Components.ChartLegend as ChartLegend exposing (Swatch(..))
import Constants exposing (intToMonth)
import Dates exposing (formatRataDie)
import DegreeDays exposing (Month, Row)
import Html
import Html.Styled exposing (Html, div, fromUnstyled)
import Svg


currentColor : String
currentColor =
    "#00008b"


comparisonColor : String
comparisonColor =
    "#f47230"


averageColor : String
averageColor =
    "#555555"


bandColor : String
bandColor =
    "#d5d5d5"


otherColor : String
otherColor =
    "#9e9e9e"


type alias Model =
    { hovering : List (CI.One Row CI.Dot) }


init : Model
init =
    { hovering = [] }


type Msg
    = OnHover (List (CI.One Row CI.Dot))


update : Msg -> Model -> Model
update (OnHover hovering) model =
    { model | hovering = hovering }


barChart : List (C.Element data msg) -> Html msg
barChart elements =
    ChartContainer.view
        [ fromUnstyled
            (C.chart
                [ CA.height 450
                , CA.width 800
                , CA.margin margin
                , CA.padding { top = 10, bottom = 0, left = 10, right = 10 }
                ]
                (axes ++ elements)
            )
        ]


{-| More space on the left than usual, the sums have up to four digits.
-}
margin : { top : Float, bottom : Float, left : Float, right : Float }
margin =
    { top = 15, bottom = 30, left = 55, right = 15 }


axes : List (C.Element data msg)
axes =
    [ C.xAxis [ CA.pinned .min, CA.color "black" ]
    , C.yAxis [ CA.color "black" ]
    , C.yLabels [ CA.withGrid, CA.color "black" ]
    ]


{-| Running total of the season in front of the range of all other seasons.
-}
viewRunningTotals :
    { rows : List Row
    , monthStarts : List ( Int, Int )
    , currentLabel : String
    , comparisonLabel : Maybe String
    , format : Float -> String
    }
    -> Model
    -> Html Msg
viewRunningTotals config model =
    let
        hasReferences =
            List.any (\row -> row.average /= Nothing) config.rows

        band =
            [ C.series (.position >> toFloat)
                [ C.stacked
                    [ C.interpolatedMaybe (\row -> Maybe.map2 (-) row.high row.low)
                        [ CA.width 0, CA.color bandColor, CA.opacity 1 ]
                        []
                    , C.interpolatedMaybe .low [ CA.width 0, CA.color bandColor, CA.opacity 0 ] []
                    ]
                ]
                config.rows
            ]

        lines =
            C.series (.position >> toFloat)
                [ C.interpolatedMaybe .average [ CA.width 2, CA.color averageColor, CA.dashed [ 6, 4 ] ] []
                , C.interpolatedMaybe .comparison [ CA.width 2, CA.color comparisonColor ] []
                , C.interpolatedMaybe .current [ CA.width 3.5, CA.color currentColor ] []
                ]
                config.rows

        monthLabels =
            C.each config.monthStarts <|
                \plane ( month, position ) ->
                    [ C.labelAt (always (toFloat position)) .min [ CA.moveDown 18, CA.alignLeft, CA.color "black" ] [ Svg.text (shortMonth month) ]
                    , C.line [ CA.x1 (toFloat position), CA.y1 plane.y.min, CA.y2 plane.y.max, CA.color "#e6e6e6" ]
                    ]

        hover =
            -- every line has a dot at this day, one tooltip covers them all
            C.each (List.take 1 model.hovering) <|
                \plane item ->
                    let
                        row =
                            CI.getData item
                    in
                    [ C.line [ CA.x1 (toFloat row.position), CA.y1 plane.y.min, CA.y2 plane.y.max, CA.color "#777" ]
                    , C.tooltip item [ CA.onLeftOrRight ] [] (tooltip row)
                    ]

        tooltip row =
            Html.b [] [ Html.text (formatRataDie row.position ++ ".") ]
                :: List.filterMap
                    (\( label, value ) ->
                        value |> Maybe.map (\v -> Html.div [] [ Html.text (label ++ ": " ++ config.format v ++ " Kd") ])
                    )
                    [ ( config.currentLabel, row.current )
                    , ( config.comparisonLabel |> Maybe.withDefault "", row.comparison )
                    , ( "Durchschnitt", row.average )
                    , ( "Minimum", row.low )
                    , ( "Maximum", row.high )
                    ]
    in
    div []
        [ ChartContainer.view
            [ fromUnstyled
                (C.chart
                    [ CA.height 450
                    , CA.width 800
                    , CA.margin margin
                    , CA.padding { top = 10, bottom = 0, left = 10, right = 10 }
                    , CE.onMouseMove OnHover (CE.getNearestX CI.dots)
                    , CE.onMouseLeave (OnHover [])
                    ]
                    ((if hasReferences then
                        band

                      else
                        []
                     )
                        ++ monthLabels
                        :: axes
                        ++ [ lines, hover ]
                    )
                )
            ]
        , ChartLegend.view
            (List.concat
                [ [ ( Line, currentColor, config.currentLabel ) ]
                , case config.comparisonLabel of
                    Just label ->
                        [ ( Line, comparisonColor, label ) ]

                    Nothing ->
                        []
                , if hasReferences then
                    [ ( Dashed, averageColor, "Durchschnitt" )
                    , ( Area, bandColor, "Minimum bis Maximum" )
                    ]

                  else
                    []
                ]
            )
        ]


monthlyBars : String -> List Month -> Html msg
monthlyBars currentLabel months =
    let
        label month =
            shortMonth month.month
                ++ (if month.until == Nothing then
                        ""

                    else
                        "*"
                   )
    in
    div []
        [ barChart
            [ C.bars [ CA.margin 0.12, CA.spacing 0.04 ]
                [ C.barMaybe .current [ CA.color currentColor ]
                , C.barMaybe .average [ CA.color otherColor ]
                ]
                months
            , C.binLabels label [ CA.moveDown 18, CA.color "black" ]
            ]
        , ChartLegend.view
            [ ( Area, currentColor, currentLabel )
            , ( Area, otherColor, "Durchschnitt" )
            ]
        ]


seasonBars :
    { format : Float -> String, average : Maybe Float }
    -> List { label : String, total : Float, color : Maybe String }
    -> Html msg
seasonBars config items =
    let
        -- at the foot of the bar, where the average line never crosses it
        sumLabel plane item =
            let
                textColor =
                    if (CI.getData item).color == Just currentColor then
                        "white"

                    else
                        "black"
            in
            [ C.label [ CA.moveUp 6, CA.fontSize 10, CA.color textColor ]
                [ Svg.text (config.format (CI.getY item)) ]
                (CI.getBottom plane item)
            ]
    in
    barChart
        ([ C.bars [ CA.margin 0.12 ]
            [ C.bar .total []
                |> C.variation (\_ item -> [ CA.color (item.color |> Maybe.withDefault otherColor) ])
            ]
            items
         , C.binLabels .label [ CA.moveDown 16, CA.fontSize 11, CA.color "black" ]
         , C.eachBar sumLabel
         ]
            ++ (case config.average of
                    Just average ->
                        [ C.line [ CA.y1 average, CA.color averageColor, CA.dashed [ 6, 4 ], CA.width 2 ] ]

                    Nothing ->
                        []
               )
        )


shortMonth : Int -> String
shortMonth month =
    intToMonth (month - 1) |> String.left 3
