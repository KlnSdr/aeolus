module Components.ChartContainer exposing (chartMargin, view)

{-| Shared wrapper and spacing for every chart in the app.

The styles are scoped to the wrapper (no global selectors), so one chart's
rules can no longer leak into another chart on the same page.

-}

import Css exposing (..)
import Css.Global exposing (descendants, selector, typeSelector)
import Css.Media as Media exposing (only, screen, withMedia)
import Html.Styled exposing (Html, div)
import Html.Styled.Attributes exposing (class, css)


{-| Space (in chart units) reserved around the plot area for the axis labels.
Without it elm-charts draws the labels outside the SVG, where they overlap
whatever follows the chart.
-}
chartMargin : { top : Float, bottom : Float, left : Float, right : Float }
chartMargin =
    { top = 15, bottom = 30, left = 45, right = 15 }


{-| The narrowest an elm-charts chart is drawn. Its labels scale with the
chart, so below this they become unreadable; narrower screens scroll the chart
horizontally instead.
-}
minChartWidth : Float
minChartWidth =
    480


view : List (Html msg) -> Html msg
view content =
    div
        [ class "chart-widget"
        , css
            [ marginTop (px 30)
            , width (pct 100)
            , minWidth zero
            , boxSizing borderBox

            -- Only scroll on narrow screens: a scroll container clips the
            -- hover tooltips, which may poke slightly outside the chart.
            , withMedia [ only screen [ Media.maxWidth (px 700) ] ]
                [ overflowX auto
                , overflowY hidden
                , paddingTop (px 15)
                , descendants
                    [ selector ".elm-charts__container"
                        [ minWidth (px minChartWidth) ]
                    ]
                ]
            , descendants
                [ selector ".elm-charts__container"
                    [ maxWidth (px 1100), margin2 zero auto ]
                , typeSelector "svg"
                    [ display block
                    , maxWidth (pct 100)
                    , height auto
                    , margin2 zero auto
                    ]
                ]
            ]
        ]
        content
