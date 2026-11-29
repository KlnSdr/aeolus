module Pages.CompareYears exposing (Model, Msg, differenceByDay, init, monthDay, update, view)

import Components.ChartContainer as ChartContainer
import Components.TemperatureProfileChart as Chart
import Components.YearDifferenceChart exposing (colorFor, temperatureBarChart)
import Css exposing (alignItems, center, displayFlex, flexWrap, justifyContent, marginLeft, marginTop, minWidth, pct, property, px, textAlign, width, wrap, zero)
import Dates exposing (formatRataDie, getCurrentTime, parseDateToRataDie)
import Dict exposing (Dict)
import Html.Styled exposing (Html, div, fromUnstyled, map, option, select, text)
import Html.Styled.Attributes exposing (css, value)
import Html.Styled.Events exposing (onInput)
import Http
import Lib.ElmChart.PieChart exposing (pie)
import List exposing (filter, length, reverse)
import Messages exposing (Message, getAllMessages)
import Readings exposing (Reading)
import RemoteData exposing (RemoteData(..), WebData)
import String exposing (fromInt, toInt)
import Time exposing (Posix, toYear, utc)
import Users exposing (User)


type alias Model =
    { user : WebData User
    , year1 : ( Maybe Int, WebData (List Reading) )
    , year2 : ( Maybe Int, WebData (List Reading) )
    , maxYear : Maybe Int
    , differences : List Reading
    , chart : Chart.Model
    , messages : WebData (List Message)
    , allReadings : Dict Int (List Reading)
    }


init : ( Model, Cmd Msg )
init =
    ( { user = Loading
      , year1 = ( Nothing, NotAsked )
      , year2 = ( Nothing, NotAsked )
      , maxYear = Nothing
      , chart = Chart.init
      , differences = []
      , messages = NotAsked
      , allReadings = Dict.empty
      }
    , Users.info UserResponded
    )


type SelectElement
    = Year1
    | Year2


type Msg
    = UserResponded (Result Http.Error User)
    | ReadingResponded1 (Result Http.Error (List Reading))
    | ReadingResponded2 (Result Http.Error (List Reading))
    | InitialReadingResponse (Result Http.Error (List Reading))
    | ChartMsg Chart.Msg
    | SelectChanged SelectElement String
    | CalculateDifferences
    | MessagesResponse (Result Http.Error (List Message))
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
            ( { model | year1 = ( Just <| toYear utc timestamp, NotAsked ), year2 = ( Just <| toYear utc timestamp, NotAsked ), maxYear = Just <| toYear utc timestamp }, Readings.forYear InitialReadingResponse (toYear utc timestamp) )

        ReadingResponded1 result ->
            case result of
                Ok readings ->
                    update CalculateDifferences { model | year1 = ( Tuple.first model.year1, Success readings ), allReadings = Dict.insert (Tuple.first model.year1 |> Maybe.withDefault 0) readings model.allReadings }

                Err _ ->
                    update CalculateDifferences { model | year1 = ( Tuple.first model.year1, RemoteData.fromResult result ) }

        ReadingResponded2 result ->
            case result of
                Ok readings ->
                    update CalculateDifferences { model | year2 = ( Tuple.first model.year2, Success readings ), allReadings = Dict.insert (Tuple.first model.year2 |> Maybe.withDefault 0) readings model.allReadings }

                Err _ ->
                    update CalculateDifferences { model | year2 = ( Tuple.first model.year1, RemoteData.fromResult result ) }

        InitialReadingResponse result ->
            case result of
                Ok readings ->
                    update CalculateDifferences { model | year1 = ( Tuple.first model.year1, Success readings ), year2 = ( Tuple.first model.year2, Success readings ), allReadings = Dict.singleton (model.year1 |> Tuple.first |> Maybe.withDefault 0) readings }

                Err _ ->
                    update CalculateDifferences { model | year1 = ( Tuple.first model.year1, RemoteData.fromResult result ), year2 = ( Tuple.first model.year2, RemoteData.fromResult result ) }

        ChartMsg subMsg ->
            ( { model | chart = Chart.update subMsg model.chart }, Cmd.none )

        SelectChanged selectType value ->
            let
                year =
                    toInt value 0

                mReadings =
                    Dict.get year model.allReadings
            in
            case selectType of
                Year1 ->
                    case mReadings of
                        Just readings ->
                            update CalculateDifferences { model | year1 = ( Just year, Success readings ) }

                        Nothing ->
                            ( { model | year1 = ( Just year, Loading ) }, Readings.forYear ReadingResponded1 year )

                Year2 ->
                    case mReadings of
                        Just readings ->
                            update CalculateDifferences { model | year2 = ( Just year, Success readings ) }

                        Nothing ->
                            ( { model | year2 = ( Just year, Loading ) }, Readings.forYear ReadingResponded2 year )

        CalculateDifferences ->
            ( { model | differences = differenceByDay (model.year1 |> Tuple.second |> getList) (model.year2 |> Tuple.second |> getList) }, Cmd.none )


getList : WebData (List Reading) -> List Reading
getList dat =
    case dat of
        NotAsked ->
            []

        Loading ->
            []

        Failure _ ->
            []

        Success readings ->
            readings


monthDay : String -> String
monthDay date =
    String.dropLeft 5 date


differenceByDay : List Reading -> List Reading -> List Reading
differenceByDay year1 year2 =
    let
        year2Dict : Dict String Reading
        year2Dict =
            Dict.fromList <|
                List.map (\r -> ( monthDay r.date, r )) year2
    in
    List.filterMap
        (\r1 ->
            Dict.get (monthDay r1.date) year2Dict
                |> Maybe.map
                    (\r2 ->
                        { date = r1.date
                        , value = r1.value - r2.value
                        }
                    )
        )
        year1


view : Model -> List (Html Msg)
view model =
    [ div
        [ css
            [ width (pct 90)
            , marginLeft (pct 5)
            , marginTop (px 50)
            , textAlign center
            ]
        ]
        [ select [ value (model.year1 |> Tuple.first |> Maybe.withDefault 2000 |> fromInt), onInput (SelectChanged Year1) ]
            (model.maxYear |> Maybe.withDefault 2000 |> List.range 2000 |> reverse |> List.map (\e -> option [] [ text (fromInt e) ]))
        , text " vergleichen mit "
        , select [ value (model.year2 |> Tuple.first |> Maybe.withDefault 2000 |> fromInt), onInput (SelectChanged Year2) ]
            (model.maxYear |> Maybe.withDefault 2000 |> List.range 2000 |> reverse |> List.map (\e -> option [] [ text (fromInt e) ]))
        , div
            [ css
                [ displayFlex
                , flexWrap wrap
                , alignItems center
                , justifyContent center
                , property "column-gap" "30px"
                ]
            ]
            -- The pie wraps below the bar chart once there is no room beside it.
            [ div
                [ css [ property "flex" "3 1 500px", minWidth zero ] ]
                [ renderChart model.differences model ]
            , div
                [ css [ property "flex" "1 1 220px", minWidth zero ] ]
                [ renderPieChart model.differences ]
            ]
        ]
    ]


renderChart : List Reading -> Model -> Html Msg
renderChart readings _ =
    let
        points =
            readings
                |> List.filterMap
                    (\reading ->
                        parseDateToRataDie reading.date
                            |> Maybe.map (\rd -> { x = toFloat rd, y = reading.value })
                    )
    in
    map ChartMsg (temperatureBarChart points (\x -> formatRataDie (round x)))


renderPieChart : List Reading -> Html Msg
renderPieChart readings =
    ChartContainer.view
        [ fromUnstyled
            (pie 300
                [ { color = colorFor 0, value = filter (\v -> v.value == 0) readings |> length |> toFloat }
                , { color = colorFor -1, value = filter (\v -> v.value < 0) readings |> length |> toFloat }
                , { color = colorFor 1, value = filter (\v -> v.value > 0) readings |> length |> toFloat }
                ]
            )
        ]
