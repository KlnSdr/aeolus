module Pages.MonthOverview exposing (Model, Msg, init, update, view)

import CommonStyles exposing (buttonStyle)
import Components.Stats exposing (readingStats)
import Components.TemperatureProfileChart as Chart
import Constants exposing (intToMonth, monthToInt, months)
import Css exposing (auto, backgroundColor, center, color, hex, hover, margin, marginTop, minWidth, pct, property, px, textAlign, width, zero)
import Css.Media exposing (only, screen, withMedia)
import Dates exposing (elmMonthToInt, formatRataDie, getCurrentTime, parseDateToRataDie)
import Dict exposing (Dict)
import FeatherIcons exposing (download, toHtml)
import File.Download as Download
import Html.Styled exposing (Html, button, div, fromUnstyled, option, p, select, table, td, text, th, tr)
import Html.Styled.Attributes exposing (css, value)
import Html.Styled.Events exposing (onClick, onInput)
import Http
import List exposing (reverse)
import Messages exposing (Message, getAllMessages)
import Readings exposing (Reading)
import RemoteData exposing (RemoteData(..), WebData)
import Round
import String exposing (fromInt, toInt)
import Time exposing (toMonth, toYear, utc)
import Users exposing (User)


type alias Model =
    { user : WebData User
    , readings : WebData (List Reading)
    , chart : Chart.Model
    , year : Maybe Int
    , maxYear : Maybe Int
    , month : Maybe Int
    , messages : WebData (List Message)
    , allReadings : Dict ( Int, Int ) (List Reading)
    }


init : ( Model, Cmd Msg )
init =
    ( { user = Loading
      , readings = NotAsked
      , chart = Chart.init
      , year = Nothing
      , maxYear = Nothing
      , month = Nothing
      , messages = NotAsked
      , allReadings = Dict.empty
      }
    , Users.info UserResponded
    )


type SelectElement
    = Year
    | Month


type Msg
    = UserResponded (Result Http.Error User)
    | ReadingResponded (Result Http.Error (List Reading))
    | ChartMsg Chart.Msg
    | SelectChanged SelectElement String
    | DownloadReadingsAsCSV
    | CsvData (Result Http.Error String)
    | MessagesResponse (Result Http.Error (List Message))
    | CurrentDate Time.Posix
    | LoadReadings Int Int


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
            ( { model | year = toYear utc timestamp |> Just, month = timestamp |> toMonth utc |> elmMonthToInt |> Just, maxYear = toYear utc timestamp |> Just }, Readings.forMonth ReadingResponded (toYear utc timestamp) (timestamp |> toMonth utc |> elmMonthToInt) )

        ReadingResponded result ->
            case result of
                Ok readings ->
                    let
                        year =
                            Maybe.withDefault 2000 model.year

                        month =
                            Maybe.withDefault 2000 model.month
                    in
                    ( { model | readings = RemoteData.fromResult result, allReadings = Dict.insert ( year, month ) readings model.allReadings }, Cmd.none )

                Err _ ->
                    ( { model | readings = RemoteData.fromResult result }, Cmd.none )

        ChartMsg subMsg ->
            ( { model | chart = Chart.update subMsg model.chart }, Cmd.none )

        SelectChanged selectType value ->
            case selectType of
                Year ->
                    update (LoadReadings (toInt value 0) (Maybe.withDefault 1 model.month)) { model | year = toInt value 0 |> Just }

                Month ->
                    update (LoadReadings (Maybe.withDefault 2000 model.year) (monthToInt value)) { model | month = monthToInt value |> Just }

        LoadReadings year month ->
            let
                mReadings =
                    Dict.get ( year, month ) model.allReadings
            in
            case mReadings of
                Just readings ->
                    ( { model | readings = Success readings }, Cmd.none )

                Nothing ->
                    ( model, Readings.forMonth ReadingResponded year month )

        DownloadReadingsAsCSV ->
            case ( model.year, model.month ) of
                ( Just year, Just month ) ->
                    ( model, Readings.downloadCsvForMonth CsvData year month )

                _ ->
                    ( model, Cmd.none )

        CsvData (Ok csv) ->
            ( model, Download.string "readings.csv" "text/csv" csv )

        CsvData (Err _) ->
            ( model, Cmd.none )


view : Model -> List (Html Msg)
view model =
    [ div
        [ css
            [ property "display" "grid"

            -- minmax(0, …) lets the chart column shrink below the chart's
            -- intrinsic width; plain "3fr" let it overflow the whole page.
            , property "grid-template-columns" "minmax(0, 3fr) minmax(max-content, 1fr)"
            , property "grid-column-gap" "20px"
            , property "grid-row-gap" "30px"
            , width (pct 60)
            , margin auto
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
            ([ select [ value (intToMonth ((model.month |> Maybe.withDefault 1) - 1)), onInput (SelectChanged Month) ] (months |> List.map (\m -> option [] [ text m ]))
             , select [ value (model.year |> Maybe.withDefault 2000 |> fromInt), onInput (SelectChanged Year) ]
                (model.maxYear |> Maybe.withDefault 2000 |> List.range 2000 |> reverse |> List.map (\e -> option [] [ text (fromInt e) ]))
             , button [ css buttonStyle, onClick DownloadReadingsAsCSV ] [ download |> FeatherIcons.withSize 12 |> toHtml [] |> fromUnstyled, text " herunterladen" ]
             ]
                ++ (case model.readings of
                        NotAsked ->
                            [ p [] [ text "Loading..." ] ]

                        Loading ->
                            [ p [] [ text "Loading..." ] ]

                        Failure _ ->
                            [ p [] [ text "Couldn't load readings." ] ]

                        Success readings ->
                            [ renderChart readings model, readingStats readings ]
                   )
            )
        , case model.readings of
            Success readings ->
                valuesTable readings

            _ ->
                valuesTable []
        ]
    ]


valuesTable : List Reading -> Html Msg
valuesTable readings =
    table []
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
    let
        points =
            readings
                |> List.filterMap
                    (\reading ->
                        parseDateToRataDie reading.date
                            |> Maybe.map (\rd -> { x = toFloat rd, y = reading.value })
                    )
    in
    Html.Styled.map ChartMsg
        (Chart.view
            { points = [ points ]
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
