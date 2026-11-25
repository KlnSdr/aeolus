module Components.YearDifferenceChart exposing (temperatureBarChart, colorFor)

import Chart as C
import Chart.Attributes as CA
import Components.ChartContainer as ChartContainer
import Html.Styled exposing (Html, fromUnstyled)


colorFor : Float -> String
colorFor value =
    if value > 0 then
        "#d62728"

    else if value < 0 then
        "#1f77b4"

    else
        "#2ca02c"


temperatureBarChart : List { x : Float, y : Float } -> (Float -> String) -> Html msg
temperatureBarChart readings xAxisLabels =
    ChartContainer.view
        [ fromUnstyled
            (C.chart
                [ CA.height 450
                , CA.width 800
                , CA.margin ChartContainer.chartMargin
                , CA.padding { top = 10, bottom = 5, left = 10, right = 10 }
                ]
                [ C.grid [ CA.color "#bbb" ]
                , C.xAxis [ CA.pinned .min, CA.color "black" ]
                , C.xLabels
                    [ CA.pinned .min
                    , CA.amount 8
                    , CA.format xAxisLabels
                    , CA.color "black"
                    ]
                , C.yAxis [ CA.color "black" ]
                , C.yLabels [ CA.withGrid, CA.color "black" ]
                , C.bars
                    []
                    [ C.bar .y []
                        |> C.variation
                            (\_ d ->
                                [ CA.color (colorFor d.y) ]
                            )
                    ]
                    readings
                ]
            )
        ]
