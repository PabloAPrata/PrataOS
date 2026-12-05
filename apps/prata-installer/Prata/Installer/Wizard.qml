import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

Control {
    id: wizard
    property bool setup: false
    property QtObject inventory: null
    property int page: 0
    property int themeMode: 0
    property bool lessMotion: false
    property bool english: false
    property int region: 0
    property int keyboard: 0
    property int timeZone: 0
    property int diskIndex: -1
    property string hostname: "prata"
    property string confirmation: ""
    property bool details: false
    property bool connectionSelected: false
    property bool credentialsValid: false
    property alias simulation: simulator
    readonly property var disks: inventory ? inventory.snapshot.disks ?? [] : simulator.disks
    readonly property var disk: disks[diskIndex] ?? null
    readonly property bool compact: width < 740 || height < 500
    readonly property bool immersive: setup || page >= 7
    readonly property int lastPage: setup ? 5 : 8
    readonly property var steps: setup
        ? [t("Boas-vindas", "Welcome"), t("Preferências", "Preferences"), t("Acessibilidade", "Accessibility"),
           t("Rede", "Network"), t("Conta", "Account"), t("Finalização", "Finish")]
        : [t("Boas-vindas", "Welcome"), t("Compatibilidade", "Compatibility"), t("Destino", "Destination"),
           t("Revisão", "Review"), t("Instalação", "Installation"), t("Conclusão", "Finish")]
    readonly property var stepMap: setup ? [0, 1, 2, 3, 4, 5] : [0, 0, 0, 1, 2, 2, 3, 4, 5]
    readonly property int activeStep: stepMap[page]
    readonly property alias tokens: colors
    readonly property alias primaryButton: primaryAction
    readonly property alias backButton: backAction
    readonly property alias scroller: scroll
    readonly property alias pageOpacity: pageLoader.opacity
    readonly property bool hostnameValid: /^[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?$/i.test(hostname)
    readonly property bool confirmationMatches: disk !== null && confirmation.trim().toUpperCase() === disk.key
    readonly property bool engineConfirmationMatches: inventory?.reviewStatus === "ready" && confirmation !== ""
                                                      && confirmation === inventory.review.confirmation
    signal finished()

    onDiskIndexChanged: inventory?.clearReview()

    onLessMotionChanged: {
        if (lessMotion) {
            pageFade.stop()
            pageLoader.opacity = 1
        }
    }

    function t(pt: string, en: string): string {
        return english ? en : pt
    }

    function reset() {
        setPage(0)
        diskIndex = -1
        confirmation = ""
    }

    function setPage(next: int) {
        if (inventory && page === 6 && next !== 6)
            inventory.clearReview()
        if (next !== 6)
            confirmation = ""
        details = false
        page = next
        scroll.contentItem.contentY = 0
        if (!primaryAction.enabled || !primaryAction.activeFocus)
            pageFocus.forceActiveFocus(Qt.OtherFocusReason)
    }

    function navigate(next: int) {
        setPage(next)
        if (!lessMotion)
            pageFade.restart()
    }

    function advance() {
        if (!primaryAction.enabled)
            return
        if (inventory && page === 4) {
            inventory.prepare(disk.key)
            navigate(6)
        } else if (inventory && page === 6) {
            inventory.startTest(confirmation)
            pageFocus.forceActiveFocus(Qt.OtherFocusReason)
        } else if (page === lastPage) {
            if (!setup && simulator.outcome !== "success")
                navigate(4)
            else
                finished()
        } else if (!setup && page === 6) {
            navigate(7)
            simulator.start()
        } else {
            navigate(page + 1)
        }
    }

    Theme {
        id: colors
        dark: wizard.themeMode === 2 || (wizard.themeMode === 0 && Qt.styleHints.colorScheme === Qt.Dark)
    }

    function revealFocusedControl() {
        const item = Window.window?.activeFocusItem
        let ancestor = item
        while (ancestor && ancestor !== pageFocus)
            ancestor = ancestor.parent
        if (!ancestor || !item || item === pageFocus)
            return
        const flickable = scroll.contentItem
        const y = item.mapToItem(body, 0, 0).y
        const top = flickable.contentY
        if (y < top + 8)
            flickable.contentY = Math.max(0, y - 8)
        else if (y + item.height > top + scroll.availableHeight - 8)
            flickable.contentY = Math.min(Math.max(0, scroll.contentHeight - scroll.availableHeight),
                                           y + item.height + 8 - scroll.availableHeight)
    }

    Connections {
        target: wizard.Window.window
        function onActiveFocusItemChanged() { Qt.callLater(wizard.revealFocusedControl) }
    }

    Connections {
        target: wizard.inventory
        function onChanged() {
            wizard.diskIndex = -1
            wizard.confirmation = ""
        }
        function onReviewChanged() { wizard.confirmation = "" }
    }

    NumberAnimation {
        id: pageFade
        target: pageLoader
        property: "opacity"
        from: 0.84
        to: 1
        duration: 135
        easing.type: Easing.OutQuad
    }

    Simulation {
        id: simulator
        onFinished: wizard.navigate(8)
        onScenarioChanged: wizard.reset()
    }

    font.family: "Noto Sans"
    font.pixelSize: 14
    palette.window: colors.canvas
    palette.windowText: colors.ink
    palette.text: colors.ink
    palette.placeholderText: colors.muted
    palette.button: colors.surface
    palette.buttonText: colors.ink
    palette.base: colors.surface
    palette.alternateBase: colors.sidebar
    palette.mid: colors.line
    palette.dark: colors.muted
    palette.highlight: colors.accent
    palette.highlightedText: "white"
    background: Rectangle { color: colors.canvas }

    contentItem: ColumnLayout {
        spacing: 0

        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: wizard.compact ? 46 : 52
            color: colors.canvas
            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: wizard.compact ? 16 : 22
                anchors.rightMargin: wizard.compact ? 16 : 22
                spacing: 10
                Label {
                    Layout.preferredWidth: wizard.compact ? 70 : 102
                    text: wizard.t("Simulação", "Simulation")
                    font.pixelSize: 12
                    color: colors.muted
                    elide: Text.ElideRight
                }
                Label {
                    Layout.fillWidth: true
                    horizontalAlignment: Text.AlignHCenter
                    text: wizard.setup ? "Prata Setup" : wizard.t("Instalar PrataOS", "Install PrataOS")
                    font.weight: Font.DemiBold
                    font.pixelSize: 14
                    elide: Text.ElideRight
                }
                ToolButton {
                    id: preferencesButton
                    Layout.preferredWidth: wizard.compact ? 70 : 102
                    Layout.preferredHeight: 40
                    objectName: "preferences"
                    text: wizard.t("Opções", "Options")
                    font.pixelSize: 13
                    background: Rectangle {
                        radius: 16
                        color: preferencesButton.hovered || preferencesButton.down ? colors.raised : "transparent"
                        border.width: preferencesButton.visualFocus ? 2 : 0
                        border.color: colors.focus
                    }
                    onClicked: preferences.open()
                }
            }
        }
        Rectangle { Layout.fillWidth: true; Layout.preferredHeight: 1; color: colors.divider }
        RowLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: 0

            Rectangle {
                Layout.preferredWidth: 168
                Layout.fillHeight: true
                visible: !wizard.compact && !wizard.immersive
                color: colors.sidebar
                ColumnLayout {
                    anchors.top: parent.top
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.leftMargin: 23
                    anchors.rightMargin: 10
                    anchors.topMargin: 34
                    spacing: 3
                    Repeater {
                        model: wizard.steps
                        delegate: Rectangle {
                            id: step
                            required property int index
                            required property string modelData
                            Layout.fillWidth: true
                            Layout.preferredHeight: 32
                            color: "transparent"
                            Accessible.role: Accessible.StaticText
                            Accessible.name: modelData + (index === wizard.activeStep ? wizard.t(", etapa atual", ", current step")
                                : index < wizard.activeStep ? wizard.t(", concluída", ", complete")
                                : wizard.t(", pendente", ", pending"))

                            RowLayout {
                                anchors.fill: parent
                                spacing: 7
                                Label {
                                    Layout.preferredWidth: 12
                                    text: step.index < wizard.activeStep ? "✓" : step.index === wizard.activeStep ? "●" : "·"
                                    color: step.index === wizard.activeStep ? colors.focus : colors.muted
                                    font.pixelSize: 12
                                    Accessible.ignored: true
                                }
                                Label {
                                    Layout.fillWidth: true
                                    text: step.modelData
                                    color: step.index === wizard.activeStep ? colors.ink : colors.muted
                                    font.pixelSize: 13
                                    font.weight: step.index === wizard.activeStep ? Font.DemiBold : Font.Normal
                                    Accessible.ignored: true
                                }
                            }
                        }
                    }
                }
            }
            ColumnLayout {
                Layout.fillWidth: true
                Layout.fillHeight: true
                spacing: 0
                Label {
                    visible: wizard.compact
                    Layout.fillWidth: true
                    leftPadding: 16
                    topPadding: 8
                    bottomPadding: 8
                    background: Rectangle { color: colors.sidebar }
                    text: wizard.t("Etapa %1 de %2", "Step %1 of %2").arg(wizard.activeStep + 1).arg(wizard.steps.length)
                        + "  ·  " + wizard.steps[wizard.activeStep]
                    color: colors.muted
                    font.pixelSize: 12
                }
                ScrollView {
                    id: scroll
                    objectName: "pageScroll"
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    Layout.preferredHeight: 0
                    Layout.minimumHeight: 0
                    clip: true
                    contentWidth: availableWidth
                    contentHeight: pageLoader.implicitHeight + (wizard.compact
                                   ? (!wizard.setup && wizard.page === 4 ? 16 : 28) : 48)
                    ScrollBar.horizontal.policy: ScrollBar.AlwaysOff
                    Item {
                        id: body
                        width: scroll.availableWidth
                        height: Math.max(scroll.availableHeight, scroll.contentHeight)
                        FocusScope {
                            id: pageFocus
                            width: Math.min(wizard.setup && wizard.page === 4 ? 454
                                            : !wizard.setup && wizard.page === 4 ? 610
                                            : !wizard.setup && wizard.page === 6 ? 450 : 550,
                                            Math.max(0, body.width - (wizard.compact ? 32 : 72)))
                            height: pageLoader.implicitHeight
                            anchors.centerIn: parent
                            Loader {
                                id: pageLoader
                                width: parent.width
                                sourceComponent: wizard.setup ? setupPages : installPages
                            }
                        }
                    }
                }
            }
        }

        Rectangle { Layout.fillWidth: true; Layout.preferredHeight: 1; color: colors.divider }
        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: wizard.compact ? 64 : 80
            color: colors.canvas
            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: wizard.compact ? 12 : 28
                anchors.rightMargin: wizard.compact ? 12 : 28
                spacing: 9
                Item { Layout.fillWidth: true }
                NavButton {
                    id: backAction
                    objectName: "back"
                    tokens: colors
                    text: !wizard.setup && wizard.page === 7 ? wizard.t("Cancelar", "Cancel") : wizard.t("Voltar", "Back")
                    enabled: wizard.page > 0 && wizard.inventory?.reviewStatus !== "testing"
                             && (wizard.setup || wizard.page < 7 || (wizard.page === 7 && simulator.canCancel))
                    visible: wizard.setup || wizard.page !== 8
                    onClicked: {
                        if (!wizard.setup && wizard.page === 7)
                            simulator.cancel()
                        else if (wizard.inventory && wizard.page === 6)
                            wizard.navigate(4)
                        else
                            wizard.navigate(wizard.page - 1)
                    }
                }
                NavButton {
                    id: primaryAction
                    objectName: "primary"
                    tokens: colors
                    primary: true
                    visible: wizard.setup || (wizard.page !== 7 && !(wizard.inventory && wizard.page === 6
                                                                      && wizard.inventory.reviewStatus !== "ready"))
                    text: {
                        if (wizard.page === wizard.lastPage) {
                            if (wizard.setup)
                                return wizard.t("Ir para o login", "Go to login")
                            return simulator.outcome === "success"
                                ? wizard.t("Simular reinício", "Simulate restart")
                                : wizard.t("Voltar ao destino", "Back to destination")
                        }
                        if (wizard.setup && wizard.page === 3 && !wizard.connectionSelected)
                            return wizard.t("Configurar depois", "Set up later")
                        if (wizard.setup && wizard.page === 4)
                            return wizard.t("Criar conta", "Create account")
                        if (!wizard.setup && wizard.page === 6)
                            return wizard.inventory ? wizard.t("Autorizar simulação", "Authorize simulation")
                                                    : wizard.t("Simular instalação", "Simulate installation")
                        return wizard.t("Continuar", "Continue")
                    }
                    enabled: {
                        if (wizard.setup)
                            return wizard.page !== 4 || wizard.credentialsValid
                        if (wizard.inventory && wizard.page >= 5)
                            return wizard.page === 6 && wizard.engineConfirmationMatches
                        switch (wizard.page) {
                        case 3: return wizard.inventory ? wizard.inventory.status === "ready"
                                                        : simulator.scenario !== Simulation.Incompatible
                        case 4: return wizard.disk?.state === "ready"
                        case 5: return wizard.hostnameValid
                        case 6: return wizard.disk?.state === "ready" && wizard.confirmationMatches
                        case 7: return false
                        default: return true
                        }
                    }
                    onClicked: wizard.advance()
                }
                Item { Layout.fillWidth: true; visible: !wizard.setup && wizard.page >= 7 }
            }
        }
    }

    Component { id: installPages; InstallPages { host: wizard } }
    Component { id: setupPages; SetupPages { host: wizard } }

    Dialog {
        id: preferences
        objectName: "previewOptions"
        title: wizard.t("Opções da prévia", "Preview options")
        anchors.centerIn: parent
        width: Math.min(390, wizard.width - 24)
        modal: true
        standardButtons: Dialog.Close
        ColumnLayout {
            anchors.fill: parent
            Label { text: wizard.t("Aparência", "Appearance") }
            ComboBox {
                Layout.fillWidth: true
                objectName: "previewTheme"
                Accessible.name: wizard.t("Aparência", "Appearance")
                model: [wizard.t("Sistema", "System"), wizard.t("Claro", "Light"), wizard.t("Escuro", "Dark")]
                currentIndex: wizard.themeMode
                onActivated: index => wizard.themeMode = index
            }
            CheckBox {
                text: wizard.t("Reduzir movimento", "Reduce motion")
                checked: wizard.lessMotion
                onToggled: wizard.lessMotion = checked
            }
            Label { visible: !wizard.setup && !wizard.inventory; text: wizard.t("Cenário de instalação", "Installation scenario") }
            ComboBox {
                Layout.fillWidth: true
                objectName: "previewScenario"
                visible: !wizard.setup && !wizard.inventory
                enabled: wizard.page !== 7
                Accessible.name: wizard.t("Cenário de instalação", "Installation scenario")
                model: [wizard.t("Discos disponíveis", "Available disks"), wizard.t("Nenhum disco", "No disks"),
                        wizard.t("Hardware incompatível", "Incompatible hardware"), wizard.t("Disco ocupado", "Busy disk"),
                        wizard.t("Espaço insuficiente", "Insufficient space"), wizard.t("Falha", "Failure"),
                        wizard.t("Interrupção", "Interruption"), wizard.t("Perda de conexão", "Connection lost"),
                        wizard.t("Progresso indeterminado", "Indeterminate progress")]
                currentIndex: simulator.scenarios.indexOf(simulator.scenario)
                onActivated: index => {
                    simulator.scenario = simulator.scenarios[index]
                    preferences.close()
                }
            }
        }
    }
}
