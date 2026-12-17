module Components.Stats exposing (..)

import Css exposing (fontSize, margin3, minWidth, property, px, rem, textAlign, zero)
import Html.Styled exposing (Html, div, h2, h3, p, text)
import Html.Styled.Attributes exposing (attribute, css)
import List exposing (length, map, sum)
import List.Extra exposing (maximumWith, minimumWith)
import Readings exposing (Reading)
import Round


readingStats : List Reading -> Html msg
readingStats readings =
    let
        min =
            case minimumWith (\a b -> compare a.value b.value) readings of
                Just val ->
                    val

                Nothing ->
                    { value = 0.0, date = "1990-01-01" }

        max =
            case maximumWith (\a b -> compare a.value b.value) readings of
                Just val ->
                    val

                Nothing ->
                    { value = 0.0, date = "1990-01-01" }

        avg =
            (readings |> map (\a -> a.value) |> sum) / (readings |> length |> toFloat)
    in
    div
        [ -- lets the browser hyphenate the long German headings
          attribute "lang" "de"
        , css
            [ textAlign Css.left
            , minWidth zero
            ]
        ]
        [ h2 [] [ text "Statistiken" ]
        , div
            [ css
                [ property "display" "grid"

                -- As many columns as fit (at most three); on narrow screens
                -- the blocks wrap instead of running off the right edge.
                , property "grid-template-columns" "repeat(auto-fit, minmax(min(100%, 11rem), 1fr))"
                , property "column-gap" "20px"
                , property "row-gap" "5px"
                ]
            ]
            [ statsBlock "Maximaltemperatur" (Round.round 1 max.value) max.date
            , statsBlock "Minimaltemperatur" (Round.round 1 min.value) min.date
            , statsBlockNoDate "Durchschnittstemperatur" (Round.round 1 avg)
            ]
        ]


statsBlock : String -> String -> String -> Html msg
statsBlock heading value date =
    div [ css [ minWidth zero ] ]
        [ h3
            [ css
                [ fontSize (rem 1.1)
                , margin3 (px 18) zero (px 10)
                , property "hyphens" "auto"
                , property "overflow-wrap" "break-word"
                ]
            ]
            [ text heading ]
        , p [ css [ margin3 zero zero (px 6) ] ] [ text value ]
        , p [ css [ margin3 zero zero (px 6) ] ] [ text date ]
        ]


statsBlockNoDate : String -> String -> Html msg
statsBlockNoDate heading value =
    statsBlock heading value ""
