module Route exposing (Route(..), fromUrl, toPath)

import Url exposing (Url)
import Url.Parser as Parser exposing (Parser, oneOf, s, top)


type Route
    = Landing
    | Login
    | Signup
    | Dashboard
    | MonthlyOverview
    | YearlyOverview
    | CompareYears
    | DataQuality
    | Reports
    | MonthlyValues
    | DegreeDays
    | Export


parser : Parser (Route -> a) a
parser =
    oneOf
        [ Parser.map Landing (s "landing")
        , Parser.map Login (s "login")
        , Parser.map Signup (s "signup")
        , Parser.map MonthlyOverview (s "month")
        , Parser.map YearlyOverview (s "year")
        , Parser.map CompareYears (s "compare")
        , Parser.map DataQuality (s "dataquality")
        , Parser.map Reports (s "reports")
        , Parser.map MonthlyValues (s "monthly-values")
        , Parser.map DegreeDays (s "degree-days")
        , Parser.map Export (s "exports")
        , Parser.map Dashboard top
        ]


fromUrl : Url -> Maybe Route
fromUrl url =
    Parser.parse parser url


toPath : Route -> String
toPath route =
    case route of
        Landing ->
            "/landing"

        Login ->
            "/login"

        Signup ->
            "/signup"

        Dashboard ->
            "/"

        MonthlyOverview ->
            "/month"

        YearlyOverview ->
            "/year"

        CompareYears ->
            "/compare"

        DataQuality ->
            "/dataquality"

        Reports ->
            "/reports"

        MonthlyValues ->
            "/monthly-values"

        DegreeDays ->
            "/degree-days"

        Export ->
            "/exports"
