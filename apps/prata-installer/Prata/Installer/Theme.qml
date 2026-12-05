import QtQuick
import QtQuick.Controls

QtObject {
    property bool dark: false
    readonly property color canvas: dark ? "#242424" : "#fafafa"
    readonly property color sidebar: dark ? "#2c2c2c" : "#f0f0f0"
    readonly property color surface: dark ? "#343434" : "#ffffff"
    readonly property color raised: dark ? "#3d3d3d" : "#eaeaea"
    readonly property color divider: dark ? "#373737" : "#e9e9e9"
    readonly property color disabledFill: dark ? "#303030" : "#eeeeee"
    readonly property color disabledInk: dark ? "#969696" : "#676767"
    readonly property color ink: dark ? "#f5f5f5" : "#202020"
    readonly property color muted: dark ? "#bcbcbc" : "#595959"
    readonly property color line: dark ? "#515151" : "#d7d7d7"
    readonly property color accent: "#007aff"
    readonly property color action: dark ? "#006bdd" : "#0065d9"
    readonly property color focus: dark ? "#64aaff" : "#0066d8"
    readonly property color selection: dark ? "#183955" : "#e7f2ff"
    readonly property color error: dark ? "#ffb8b1" : "#9a2b24"
    readonly property color warning: dark ? "#ffd194" : "#704212"
    readonly property color success: dark ? "#a3e4c3" : "#19664b"
}
