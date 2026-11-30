module Readings exposing (Reading, all, decoder, downloadCsvForMonth, downloadCsvForYear, forMonth, forYear, last, uploadValue)

import Constants exposing (api_url)
import Http exposing (header, jsonBody, request)
import Json.Decode as Decode exposing (Decoder)
import Json.Encode as Encode
import String exposing (fromInt)


type alias Reading =
    { value : Float
    , date : String
    }


forYear : (Result Http.Error (List Reading) -> msg) -> Int -> Cmd msg
forYear toMsg year =
    request
        { method = "GET"
        , url = api_url ++ "/rest/readings/" ++ fromInt year
        , headers = []
        , expect = Http.expectJson toMsg listDecoder
        , body = jsonBody (Encode.object [])
        , timeout = Nothing
        , tracker = Nothing
        }


forMonth : (Result Http.Error (List Reading) -> msg) -> Int -> Int -> Cmd msg
forMonth toMsg year month =
    request
        { method = "GET"
        , url = api_url ++ "/rest/readings/" ++ fromInt year ++ "/" ++ fromInt month
        , headers = []
        , expect = Http.expectJson toMsg listDecoder
        , body = jsonBody (Encode.object [])
        , timeout = Nothing
        , tracker = Nothing
        }


last : (Result Http.Error Reading -> msg) -> Cmd msg
last toMsg =
    request
        { method = "GET"
        , url = api_url ++ "/rest/readings/last"
        , headers = []
        , expect = Http.expectJson toMsg decoder
        , body = jsonBody (Encode.object [])
        , timeout = Nothing
        , tracker = Nothing
        }


all : (Result Http.Error (List Reading) -> msg) -> Cmd msg
all toMsg =
    request
        { method = "GET"
        , url = api_url ++ "/rest/readings/all"
        , headers = []
        , expect = Http.expectJson toMsg listDecoder
        , body = jsonBody (Encode.object [])
        , timeout = Nothing
        , tracker = Nothing
        }


uploadValue : String -> String -> (Result Http.Error () -> msg) -> Cmd msg
uploadValue date value toMsg =
    request
        { method = "POST"
        , url = api_url ++ "/rest/readings"
        , headers = [ header "Content-Type" "application/json" ]
        , body =
            jsonBody
                (Encode.object
                    [ ( "value", Encode.string value )
                    , ( "date", Encode.string date )
                    ]
                )
        , expect = Http.expectStringResponse toMsg addResponseToResult
        , timeout = Nothing
        , tracker = Nothing
        }


addResponseToResult : Http.Response String -> Result Http.Error ()
addResponseToResult response =
    case response of
        Http.BadUrl_ url ->
            Err (Http.BadUrl url)

        Http.Timeout_ ->
            Err Http.Timeout

        Http.NetworkError_ ->
            Err Http.NetworkError

        Http.BadStatus_ metadata _ ->
            Err (Http.BadStatus metadata.statusCode)

        Http.GoodStatus_ _ _ ->
            Ok ()


listDecoder : Decoder (List Reading)
listDecoder =
    Decode.field "readings" (Decode.list decoder)


decoder : Decoder Reading
decoder =
    Decode.map2 Reading
        (Decode.field "value" Decode.float)
        (Decode.field "date" Decode.string)


downloadCsvForMonth : (Result Http.Error String -> msg) -> Int -> Int -> Cmd msg
downloadCsvForMonth toMsg year month =
    request
        { method = "GET"
        , url = api_url ++ "/rest/readings/" ++ fromInt year ++ "/" ++ fromInt month
        , headers =
            [ header "Accept" "text/csv"
            ]
        , expect = Http.expectString toMsg
        , body = Http.emptyBody
        , timeout = Nothing
        , tracker = Nothing
        }


downloadCsvForYear : (Result Http.Error String -> msg) -> Int -> Cmd msg
downloadCsvForYear toMsg year =
    request
        { method = "GET"
        , url = api_url ++ "/rest/readings/" ++ fromInt year
        , headers =
            [ header "Accept" "text/csv"
            ]
        , expect = Http.expectString toMsg
        , body = Http.emptyBody
        , timeout = Nothing
        , tracker = Nothing
        }
