import QtQuick
import QtQuick.Controls

ApplicationWindow {
    id: window
    property bool setup: false
    property QtObject inventory: null
    property QtObject installClient: null
    property bool productionInstall: false
    width: Math.min(960, Screen.desktopAvailableWidth - 24)
    height: Math.min(640, Screen.desktopAvailableHeight - 48)
    minimumWidth: 360
    minimumHeight: 300
    visible: true
    title: setup ? "Prata Setup" : "Prata Installer"
    Wizard {
        anchors.fill: parent
        setup: window.setup
        inventory: window.inventory
        installClient: window.installClient
        productionInstall: window.productionInstall
        onFinished: window.close()
    }
}
