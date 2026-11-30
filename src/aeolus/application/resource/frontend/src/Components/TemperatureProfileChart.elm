module Components.TemperatureProfileChart exposing (Model, Msg, Point, init, update, view)

import Chart as C
import Chart.Attributes as CA
import Chart.Events as CE
import Chart.Item as CI
import Components.ChartContainer as ChartContainer
import Html
import Html.Styled exposing (Html, fromUnstyled)


type alias Point =
    { x : Float, y : Float }


type alias Model =
    { hovering : List (CI.One Point CI.Dot)
    }


init : Model
init =
    { hovering = [] }


type Msg
    = OnHover (List (CI.One Point CI.Dot))


update : Msg -> Model -> Model
update (OnHover hovering) model =
    { model | hovering = hovering }


seriesColors : List String
seriesColors =
    [ "#00008b"
    , "#f47230"
    , "#00b894"
    , "#f2a600"
    , "#ee7fac"
    , "#008a17"
    , "#6a4ce2"
    , "#ec4647"
    ]


colorAt : List String -> Int -> String
colorAt colors i =
    colors
        |> List.drop i
        |> List.head
        |> Maybe.withDefault "#9e9e9e"


view :
    { points : List (List Point)
    , xAxisLabel : Float -> String
    , tooltipLines : Maybe (Float -> Float -> List String)
    , showPoints : Bool
    , colorOverwrite : List String
    }
    -> Model
    -> Html Msg
view config model =
    ChartContainer.view
        [ fromUnstyled
            (C.chart
                ([ CA.height 450
                 , CA.width 800
                 , CA.margin ChartContainer.chartMargin
                 , CA.padding { top = 10, bottom = 5, left = 10, right = 10 }
                 ]
                    ++ (case config.tooltipLines of
                            Just _ ->
                                [ CE.onMouseMove OnHover (CE.getNearest CI.dots)
                                , CE.onMouseLeave (OnHover [])
                                ]

                            Nothing ->
                                []
                       )
                )
                ([ C.grid [ CA.color "#bbb" ]
                 , C.xAxis [ CA.pinned .min, CA.color "black" ]
                 , C.xLabels
                    [ CA.pinned .min
                    , CA.amount 8
                    , CA.format config.xAxisLabel
                    , CA.color "black"
                    ]
                 , C.yAxis [ CA.color "black" ]
                 , C.yLabels [ CA.withGrid, CA.color "black" ]
                 ]
                    ++ (config.points
                            |> List.indexedMap
                                (\index points ->
                                    C.series .x
                                        [ C.interpolated .y
                                            ((if List.length points <= 1000 then
                                                [ CA.monotone ]

                                              else
                                                []
                                             )
                                                ++ [ CA.color
                                                        ((if List.length config.colorOverwrite > index then
                                                            colorAt config.colorOverwrite

                                                          else
                                                            colorAt seriesColors
                                                         )
                                                            index
                                                        )
                                                   ]
                                            )
                                            (if config.showPoints then
                                                [ CA.circle ]

                                             else
                                                []
                                            )
                                        ]
                                        points
                                )
                       )
                    ++ (case config.tooltipLines of
                            Just tooltipLines ->
                                [ C.each model.hovering <|
                                    \_ item ->
                                        [ C.tooltip item
                                            []
                                            []
                                            (tooltipLines (CI.getX item) (CI.getY item)
                                                |> List.map Html.text
                                            )
                                        ]
                                ]

                            Nothing ->
                                []
                       )
                )
            )
        ]
