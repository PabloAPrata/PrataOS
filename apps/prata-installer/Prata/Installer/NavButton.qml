import QtQuick
import QtQuick.Controls

Button {
    id: button
    required property Theme tokens
    property bool primary: false
    implicitHeight: 48
    implicitWidth: Math.max(100, caption.implicitWidth + 38)
    hoverEnabled: true
    font.pixelSize: 14
    font.weight: Font.DemiBold
    contentItem: Text {
        id: caption
        text: button.text
        font: button.font
        horizontalAlignment: Text.AlignHCenter
        verticalAlignment: Text.AlignVCenter
        color: !button.enabled ? button.tokens.disabledInk
             : button.primary ? "white" : button.tokens.ink
    }
    background: Rectangle {
        id: pill
        radius: height / 2
        color: {
            if (!button.enabled)
                return button.tokens.disabledFill
            if (button.primary)
                return button.down || button.hovered ? Qt.darker(button.tokens.action, 1.12) : button.tokens.action
            return button.down || button.hovered ? Qt.darker(button.tokens.raised, 1.08) : button.tokens.raised
        }
        Rectangle {
            anchors.fill: parent
            anchors.margins: -3
            visible: button.visualFocus
            color: "transparent"
            radius: pill.radius + 3
            border.width: 2
            border.color: button.tokens.focus
        }
    }
}
