module Components.MonthlyValuesChart exposing (Point, view)

import Chart as C
import Chart.Attributes as CA
import Components.ChartContainer as ChartContainer
import Css exposing (alignItems, backgroundColor, center, displayFlex, flexShrink, fontSize, hex, int, justifyContent, marginTop, property, px, width)
import Html.Styled exposing (Html, div, fromUnstyled, span, text)
import Html.Styled.Attributes exposing (css)
import List.Extra


type alias Point =
    { index : Float
    , label : String
    , highTariffPower : Float
    , lowTariffPower : Float
    , householdPower : Float
    , operatingHoursHeating : Float
    , operatingHoursWater : Float
    }


labelAt : List Point -> Float -> String
labelAt points x =
    points
        |> List.Extra.getAt (round x - 1)
        |> Maybe.map .label
        |> Maybe.withDefault ""


view : List Point -> Html msg
view points =
    div []
        [ ChartContainer.view [ chart points ]
        , legend
        ]


chart : List Point -> Html msg
chart points =
    fromUnstyled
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
                    , CA.amount (List.length points)
                    , CA.format (labelAt points)
                    , CA.color "black"
                    ]
                , C.yAxis [ CA.color "black" ]
                , C.yLabels [ CA.withGrid, CA.color "black" ]
                , C.bars
                    []
                    [ C.stacked
                        [ C.bar .operatingHoursHeating [ CA.color "#666699" ]
                        , C.bar .operatingHoursWater [ CA.color "#668399" ]
                        ]
                    ]
                    points
                , C.series .index
                    [ C.interpolated .highTariffPower [ CA.monotone, CA.width 2, CA.color "#0000ff" ] []
                    , C.interpolated .lowTariffPower [ CA.monotone, CA.width 2, CA.color "#00ccff" ] []
                    , C.interpolated .householdPower [ CA.monotone, CA.width 2, CA.color "#ff6600" ] []
                    ]
                    points
                ]
            )


legend : Html msg
legend =
    div
        [ css
            [ displayFlex
            , property "gap" "15px"
            , property "flex-wrap" "wrap"
            , property "row-gap" "6px"
            , justifyContent center
            , marginTop (px 15)
            , fontSize (px 14)
            ]
        ]
        [ legendItem Line "#0000ff" "Hochtarifstrom"
        , legendItem Line "#00ccff" "Niedrigtarifstrom"
        , legendItem Line "#ff6600" "Hausstrom"
        , legendItem Bar "#666699" "Betriebsstunden Heizung"
        , legendItem Bar "#668399" "Betriebsstunden Wasser"
        ]


type Swatch
    = Line
    | Bar


{-| Lines get a line swatch and bars a square, so the legend matches the marks.
-}
legendItem : Swatch -> String -> String -> Html msg
legendItem swatch color label =
    div [ css [ displayFlex, alignItems center, property "gap" "6px" ] ]
        [ span
            [ css
                ([ backgroundColor (hex (String.dropLeft 1 color))
                 , Css.display Css.inlineBlock
                 , flexShrink (int 0)
                 ]
                    ++ (case swatch of
                            Line ->
                                [ width (px 16), Css.height (px 3), Css.borderRadius (px 2) ]

                            Bar ->
                                [ width (px 12), Css.height (px 12) ]
                       )
                )
            ]
            []
        , text label
        ]
