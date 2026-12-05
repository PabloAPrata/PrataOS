import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

ColumnLayout {
    id: heading
    required property Theme tokens
    required property string title
    property string subtitle
    property string iconName
    property bool brand: false
    property bool centered: false
    property bool large: false
    property string artwork
    property int artworkSize: large ? 134 : 68
    spacing: large ? 10 : 6

    Rectangle {
        Layout.alignment: heading.centered ? Qt.AlignHCenter : Qt.AlignLeft
        Layout.preferredWidth: heading.artworkSize
        Layout.preferredHeight: heading.artworkSize
        visible: heading.brand || heading.artwork.length > 0 || heading.iconName.length > 0
        radius: 16
        color: heading.brand || heading.artwork.length > 0 ? "transparent" : heading.tokens.raised
        Image {
            anchors.fill: parent
            source: heading.brand ? "mark.svg" : heading.artwork
            sourceSize.width: width * 2
            sourceSize.height: height * 2
            fillMode: Image.PreserveAspectFit
        }
        Glyph {
            anchors.fill: parent
            anchors.margins: 15
            visible: !heading.brand && heading.artwork.length === 0
            name: heading.iconName
        }
    }
    Label {
        Layout.fillWidth: true
        Layout.topMargin: heading.large ? 6 : 2
        text: heading.title
        wrapMode: Text.WordWrap
        font.pixelSize: heading.large ? 36 : 27
        font.weight: Font.DemiBold
        horizontalAlignment: heading.centered ? Text.AlignHCenter : Text.AlignLeft
        Accessible.role: Accessible.Heading
    }
    Label {
        Layout.fillWidth: true
        visible: text.length > 0
        text: heading.subtitle
        wrapMode: Text.WordWrap
        color: heading.tokens.muted
        font.pixelSize: heading.large ? 16 : 15
        horizontalAlignment: heading.centered ? Text.AlignHCenter : Text.AlignLeft
    }
}
