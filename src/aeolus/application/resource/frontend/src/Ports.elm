port module Ports exposing (Setting, loadSetting, openInNewTab, saveSetting, settingLoaded)


port openInNewTab : String -> Cmd msg


type alias Setting =
    { key : String
    , value : Maybe String
    }


port saveSetting : Setting -> Cmd msg


port loadSetting : String -> Cmd msg


port settingLoaded : (Setting -> msg) -> Sub msg
