import QtQuick
import QtQuick.Controls

TextField {
    id: field
    required property Theme tokens
    property string validationMessage
    implicitHeight: 44
    leftPadding: 12
    rightPadding: 12
    color: enabled ? tokens.ink : tokens.disabledInk
    Accessible.role: Accessible.EditableText
    Accessible.editable: enabled && !readOnly
    Accessible.focusable: enabled && activeFocusOnTab
    Accessible.description: validationMessage
    background: Rectangle {
        radius: 10
        color: !field.enabled ? field.tokens.disabledFill
             : field.tokens.dark ? field.tokens.surface : "#f4f4f4"
        border.width: field.activeFocus || field.validationMessage ? 2 : 1
        border.color: field.validationMessage ? field.tokens.error
                      : field.activeFocus ? field.tokens.focus : field.tokens.line
        Rectangle {
            anchors.fill: parent
            anchors.margins: -3
            radius: 13
            color: "transparent"
            border.color: field.tokens.focus
            visible: field.activeFocus && field.validationMessage.length > 0
        }
    }
}
