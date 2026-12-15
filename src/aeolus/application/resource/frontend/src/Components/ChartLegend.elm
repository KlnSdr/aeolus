module Components.ChartLegend exposing (Swatch(..), view)

{-| A legend whose swatches look like the marks they stand for.
-}

import Css exposing (alignItems, backgroundColor, borderRadius, borderTop3, center, dashed, display, displayFlex, flexShrink, fontSize, height, hex, inlineBlock, int, justifyContent, marginTop, property, px, width)
import Html.Styled exposing (Html, div, span, text)
import Html.Styled.Attributes exposing (css)


type Swatch
    = Line
    | Dashed
    | Area


view : List ( Swatch, String, String ) -> Html msg
view items =
    div
        [ css
            [ displayFlex
            , property "flex-wrap" "wrap"
            , property "gap" "6px 15px"
            , justifyContent center
            , marginTop (px 15)
            , fontSize (px 14)
            ]
        ]
        (List.map viewItem items)


viewItem : ( Swatch, String, String ) -> Html msg
viewItem ( swatch, color, label ) =
    div [ css [ displayFlex, alignItems center, property "gap" "6px" ] ]
        [ span
            [ css
                ([ display inlineBlock, flexShrink (int 0) ]
                    ++ (case swatch of
                            Line ->
                                [ width (px 16), height (px 3), borderRadius (px 2), backgroundColor (hex color) ]

                            Dashed ->
                                [ width (px 16), borderTop3 (px 2) dashed (hex color) ]

                            Area ->
                                [ width (px 12), height (px 12), backgroundColor (hex color) ]
                       )
                )
            ]
            []
        , text label
        ]
