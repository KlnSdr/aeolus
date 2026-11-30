module Pages.YearOverview exposing (Model, Msg, init, update, view)

import Array
import Bitwise exposing (and)
import CommonStyles exposing (buttonStyle)
import Components.Stats exposing (readingStats)
import Components.TemperatureProfileChart as Chart
import Css exposing (backgroundColor, block, center, color, display, hex, hover, margin, marginTop, maxHeight, minWidth, overflow, pct, property, px, scroll, textAlign, vh, width, zero)
import Css.Media exposing (only, screen, withMedia)
import Dates exposing (formatRataDie, formatRataDieWithYear, getCurrentTime, parseDateToRataDie)
import Dict exposing (Dict)
import FeatherIcons exposing (download, toHtml)
import File.Download as Download
import Html.Styled exposing (Html, button, div, fromUnstyled, map, option, p, select, table, td, text, th, tr)
import Html.Styled.Attributes exposing (css, value)
import Html.Styled.Events exposing (onClick, onInput)
import Html.Styled.Lazy exposing (lazy, lazy3)
import Http
import List exposing (reverse)
import Messages exposing (Message, getAllMessages)
import Readings exposing (Reading)
import RemoteData exposing (RemoteData(..), WebData)
import Round
import String exposing (fromInt, toInt)
import Time exposing (Posix, toYear, utc)
import Users exposing (User)


type ChartType
    = Single
    | All


type alias Model =
    { user : WebData User
    , readings : WebData (List Reading)
    , chart : Chart.Model
    , year : Maybe Int
    , maxYear : Maybe Int
    , messages : WebData (List Message)
    , allReadings : Dict Int (List Reading)
    , allReadingsList : WebData (List Reading)
    , chartType : ChartType
    , computedDataPoints : List Chart.Point
    , movingAveragePointsYear : List Chart.Point
    , movingAveragePointsMonth : List Chart.Point
    }


init : ( Model, Cmd Msg )
init =
    ( { user = Loading
      , readings = NotAsked
      , chart = Chart.init
      , year = Nothing
      , maxYear = Nothing
      , messages = NotAsked
      , allReadings = Dict.empty
      , allReadingsList = NotAsked
      , chartType = Single
      , movingAveragePointsYear = []
      , movingAveragePointsMonth = []
      , computedDataPoints = []
      }
    , Users.info UserResponded
    )


type SelectElement
    = Year


type Msg
    = UserResponded (Result Http.Error User)
    | ReadingResponded (Result Http.Error (List Reading))
    | ChartMsg Chart.Msg
    | SelectChanged SelectElement String
    | DownloadReadingsAsCSV
    | CsvData (Result Http.Error String)
    | MessagesResponse (Result Http.Error (List Message))
    | LoadAllReadings
    | ShowSingleYear
    | AllReadingsResponse (Result Http.Error (List Reading))
    | CurrentDate Posix


toInt : String -> Int -> Int
toInt str default =
    case str |> String.toInt of
        Just val ->
            val

        Nothing ->
            default


update : Msg -> Model -> ( Model, Cmd Msg )
update msg model =
    case msg of
        UserResponded result ->
            ( Users.handleResponse result model, getAllMessages MessagesResponse )

        MessagesResponse response ->
            case response of
                Ok messages ->
                    ( { model | messages = Success messages }, getCurrentTime CurrentDate )

                Err err ->
                    ( { model | messages = Failure err }, getCurrentTime CurrentDate )

        CurrentDate timestamp ->
            ( { model | year = Just <| toYear utc timestamp, maxYear = Just <| toYear utc timestamp }, Readings.forYear ReadingResponded (toYear utc timestamp) )

        ReadingResponded result ->
            case result of
                Ok readings ->
                    ( { model
                        | readings = RemoteData.fromResult result
                        , allReadings = Dict.insert (model.year |> Maybe.withDefault 2000) readings model.allReadings
                      }
                    , Cmd.none
                    )

                Err _ ->
                    ( { model
                        | readings = RemoteData.fromResult result
                      }
                    , Cmd.none
                    )

        ChartMsg subMsg ->
            ( { model | chart = Chart.update subMsg model.chart }, Cmd.none )

        SelectChanged selectType value ->
            case selectType of
                Year ->
                    let
                        year =
                            toInt value 0

                        mReadings =
                            Dict.get year model.allReadings
                    in
                    case mReadings of
                        Just readings ->
                            ( { model | year = Just year, readings = Success readings }, Cmd.none )

                        Nothing ->
                            ( { model | year = Just year }, Readings.forYear ReadingResponded (toInt value 0) )

        DownloadReadingsAsCSV ->
            case model.year of
                Just year ->
                    ( model, Readings.downloadCsvForYear CsvData year )

                Nothing ->
                    ( model, Cmd.none )

        CsvData (Ok csv) ->
            ( model, Download.string "readings.csv" "text/csv" csv )

        CsvData (Err _) ->
            ( model, Cmd.none )

        LoadAllReadings ->
            if
                List.all List.isEmpty
                    [ model.movingAveragePointsYear
                    , model.movingAveragePointsMonth
                    , model.computedDataPoints
                    ]
            then
                ( { model | allReadingsList = Loading, chartType = All }, Readings.all AllReadingsResponse )

            else
                ( { model | chartType = All }, Cmd.none )

        AllReadingsResponse response ->
            case response of
                Ok readings ->
                    let
                        points =
                            readingsToPoints readings
                    in
                    ( { model
                        | allReadingsList = RemoteData.fromResult response
                        , movingAveragePointsYear = centeredMovingAverage 182 points
                        , movingAveragePointsMonth = centeredMovingAverage 15 points
                        , computedDataPoints = points
                      }
                    , Cmd.none
                    )

                Err _ ->
                    ( { model
                        | allReadingsList = RemoteData.fromResult response
                        , movingAveragePointsYear = []
                        , movingAveragePointsMonth = []
                        , computedDataPoints = []
                      }
                    , Cmd.none
                    )

        ShowSingleYear ->
            ( { model | chartType = Single }, Cmd.none )


view : Model -> List (Html Msg)
view model =
    case model.chartType of
        Single ->
            viewSingleYear model

        All ->
            viewAllYears model


viewSingleYear : Model -> List (Html Msg)
viewSingleYear model =
    [ div
        [ css
            [ property "display" "grid"
            , property "grid-template-columns" "minmax(0, 3fr) minmax(max-content, 1fr)"
            , property "grid-column-gap" "20px"
            , property "grid-row-gap" "30px"
            , width (pct 60)
            , margin Css.auto
            , marginTop (px 50)
            , textAlign center
            , withMedia [ only screen [ Css.Media.maxWidth (px 1400) ] ]
                [ width (pct 90) ]
            , withMedia [ only screen [ Css.Media.maxWidth (px 800) ] ]
                [ property "grid-template-columns" "minmax(0, 1fr)"
                , width (pct 95)
                ]
            ]
        ]
        [ div
            [ css [ minWidth zero ]
            ]
            ([ select [ value (model.year |> Maybe.withDefault 2000 |> fromInt), onInput (SelectChanged Year) ]
                (model.maxYear |> Maybe.withDefault 2000 |> List.range 2000 |> reverse |> List.map (\e -> option [] [ text (fromInt e) ]))
             , button [ css buttonStyle, onClick DownloadReadingsAsCSV ] [ download |> FeatherIcons.withSize 12 |> toHtml [] |> fromUnstyled, text " herunterladen" ]
             , button [ css buttonStyle, onClick LoadAllReadings ] [ text "alle Jahre anzeigen" ]
             ]
                ++ (case model.readings of
                        NotAsked ->
                            [ p [] [ text "Loading..." ] ]

                        Loading ->
                            [ p [] [ text "Loading..." ] ]

                        Failure _ ->
                            [ p [] [ text "Couldn't load readings." ] ]

                        Success readings ->
                            [ renderChart readings model, lazy readingStats readings ]
                   )
            )
        , case model.readings of
            Success readings ->
                lazy valuesTable readings

            _ ->
                valuesTable []
        ]
    ]


viewAllYears : Model -> List (Html Msg)
viewAllYears model =
    [ div
        [ css
            [ property "display" "grid"
            , property "grid-template-columns" "1fr"
            , property "grid-column-gap" "20px"
            , property "grid-row-gap" "30px"
            , width (pct 60)
            , margin Css.auto
            , marginTop (px 50)
            , textAlign center
            , withMedia [ only screen [ Css.Media.maxWidth (px 1400) ] ]
                [ width (pct 90) ]
            , withMedia [ only screen [ Css.Media.maxWidth (px 800) ] ]
                [ property "grid-template-columns" "minmax(0, 1fr)"
                , width (pct 95)
                ]
            ]
        ]
        [ div
            [ css [ minWidth zero ]
            ]
            (button [ css buttonStyle, onClick ShowSingleYear ] [ text "ein Jahr anzeigen" ]
                :: (case model.allReadingsList of
                        NotAsked ->
                            [ p [] [ text "Loading..." ] ]

                        Loading ->
                            [ p [] [ text "Loading..." ] ]

                        Failure _ ->
                            [ p [] [ text "Couldn't load readings." ] ]

                        Success readings ->
                            [ lazy3 renderChartWithoutToolTip
                                model.computedDataPoints
                                model.movingAveragePointsYear
                                model.movingAveragePointsMonth
                            , lazy readingStats readings
                            ]
                   )
            )
        ]
    ]


valuesTable : List Reading -> Html Msg
valuesTable readings =
    table [ css [ overflow scroll, maxHeight (vh 80), display block ] ]
        (tr []
            [ th [] [ text "Datum" ]
            , th [] [ text "Temperatur" ]
            ]
            :: (readings
                    |> List.map
                        (\r ->
                            tr
                                [ css
                                    [ hover
                                        [ backgroundColor (hex "#00008b")
                                        , color (hex "#f9f9f9")
                                        ]
                                    ]
                                ]
                                [ td [] [ r.date |> text ]
                                , td [] [ r.value |> Round.round 2 |> text ]
                                ]
                        )
               )
        )


renderChart : List Reading -> Model -> Html Msg
renderChart readings model =
    map ChartMsg
        (Chart.view
            { points = [ readingsToPoints readings ]
            , xAxisLabel = \x -> formatRataDie (round x)
            , tooltipLines =
                Just <|
                    \x y ->
                        [ formatRataDie (round x) ++ ": "
                        , Round.round 1 y ++ " °C"
                        ]
            , showPoints = True
            , colorOverwrite = []
            }
            model.chart
        )


renderChartWithoutToolTip : List Chart.Point -> List Chart.Point -> List Chart.Point -> Html Msg
renderChartWithoutToolTip rawPoints yearAverage monthAverage =
    map ChartMsg
        (Chart.view
            { points = [ rawPoints, monthAverage, yearAverage ]
            , xAxisLabel = \x -> formatRataDieWithYear (round x)
            , tooltipLines = Nothing
            , showPoints = False
            , colorOverwrite = [ "#9e9e9e", "#00008b", "#f47230" ]
            }
            Chart.init
        )


readingsToPoints : List Reading -> List Chart.Point
readingsToPoints readings =
    readings
        |> List.filterMap
            (\reading ->
                parseDateToRataDie reading.date
                    |> Maybe.map (\rd -> { x = toFloat rd, y = reading.value })
            )


centeredMovingAverage : Int -> List Chart.Point -> List Chart.Point
centeredMovingAverage halfWidth points =
    let
        window =
            2 * halfWidth + 1

        -- prefix[k] = sum of the first k y-values
        prefix =
            points
                |> List.foldl (\p ( acc, sums ) -> ( acc + p.y, (acc + p.y) :: sums )) ( 0, [ 0 ] )
                |> Tuple.second
                |> List.reverse
                |> Array.fromList

        n =
            Array.length prefix - 1

        sumAt k =
            Array.get k prefix |> Maybe.withDefault 0
    in
    points
        |> List.indexedMap
            (\i p ->
                { x = p.x
                , y = (sumAt (i + halfWidth + 1) - sumAt (i - halfWidth)) / toFloat window
                }
            )
        |> List.drop halfWidth
        |> List.take (n - 2 * halfWidth)
