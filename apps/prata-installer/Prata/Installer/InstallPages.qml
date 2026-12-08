import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

Loader {
    id: pages
    required property var host
    readonly property Theme tokens: host.tokens
    readonly property Simulation sim: host.simulation
    sourceComponent: host.realInstall && host.page === 6 ? productionReview
        : host.qa && host.page === 6 ? qaReview
        : host.qa && host.page === 7 ? qaProgress
        : host.qa && host.page === 8 ? qaResult
        : host.inventory && host.page === 6 ? engineReview
        : [welcome, localePage, notices, compatibility, destination, options, review, progressPage, result][host.page]

    function t(pt: string, en: string): string { return host.t(pt, en) }
    function submitQa(): bool { return host.qa && host.page === 6 && item ? item.submit() : false }
    function phaseLabel(phase: string): string {
        switch (phase) {
        case "validate": return t("Validar plano", "Validate plan")
        case "verify_media": return t("Verificar mídia", "Verify media")
        case "storage": return t("Preparar armazenamento", "Prepare storage")
        case "deploy": return t("Implantar sistema", "Deploy system")
        case "configure": return t("Configurar sistema", "Configure system")
        case "boot": return t("Preparar boot", "Prepare boot")
        case "finalize": return t("Finalizar", "Finalize")
        default: return ""
        }
    }
    function diskArtwork(disk: var): string {
        switch (disk?.kind) {
        case "usb": return "icons/usb-illustration.svg"
        case "nvme": return "icons/nvme-illustration.svg"
        case "generic": return "icons/drive-illustration.svg"
        case "hdd": return "icons/drive-illustration.svg"
        default: return "icons/ssd-illustration.svg"
        }
    }
    function diskType(disk: var): string {
        switch (disk.kind) {
        case "usb": return "USB"
        case "nvme": return "SSD NVMe"
        case "hdd": return "HDD SATA"
        case "generic": return t("Unidade", "Drive")
        default: return "SSD SATA"
        }
    }

    function diskStatus(disk: var): string {
        if (disk.state !== "unavailable")
            return diskState(disk.state)
        switch (disk.reasons?.[0]) {
        case "live-media-unverified": return t("Mídia live não verificada", "Live media unverified")
        case "uefi-required": return t("Requer UEFI", "UEFI required")
        case "no-persistent-id": return t("Sem identificador persistente", "No persistent identifier")
        case "read-only": return t("Somente leitura", "Read-only")
        case "insufficient-capacity": return diskState("small")
        case "has-dependent-devices": return t("Possui partições ou dependências", "Has partitions or dependent devices")
        case "in-use": return diskState("busy")
        case "has-storage-signature": return t("Contém dados de armazenamento", "Contains storage signatures")
        default: return t("Disco inelegível", "Ineligible disk")
        }
    }
    function diskState(state: string): string {
        switch (state) {
        case "ready": return t("Disponível", "Available")
        case "busy": return t("Em uso", "In use")
        case "small": return t("Espaço insuficiente", "Insufficient space")
        default: return t("Mídia de instalação", "Installation media")
        }
    }

    Component {
        id: welcome
        ColumnLayout {
            spacing: 16
            PageHeading {
                Layout.fillWidth: true
                tokens: pages.tokens
                title: pages.t("Bem-vindo ao PrataOS", "Welcome to PrataOS")
                subtitle: pages.t("Vamos preparar o PrataOS para este computador.", "Let’s get PrataOS ready for this computer.")
                brand: true
                centered: true
                large: !pages.host.compact
                artworkSize: pages.host.compact ? 94 : 166
            }
            Label {
                Layout.fillWidth: true
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.WordWrap
                text: pages.host.qa
                    ? (pages.host.realInstall
                        ? pages.t("Instalação real offline do PrataOS. O destino selecionado será formatado após confirmação e autorização.", "Real offline PrataOS installation. The selected target will be formatted after confirmation and authorization.")
                        : pages.t("QA isolado: use apenas dados fictícios. Nenhum disco será alterado.", "Isolated QA: use fictional data only. No drives will be changed."))
                    : pages.host.inventory
                    ? pages.t("Consulta de hardware em modo somente leitura.", "Read-only hardware inspection.")
                    : pages.t("Esta prévia usa discos simulados.", "This preview uses simulated disks.")
                color: pages.tokens.muted
                font.pixelSize: 13
            }
        }
    }
    Component {
        id: localePage
        ColumnLayout {
            spacing: 9
            PageHeading {
                Layout.fillWidth: true
                Layout.bottomMargin: 8
                tokens: pages.tokens
                iconName: "preferences-desktop-locale"
                title: pages.t("Idioma e teclado", "Language and keyboard")
                subtitle: pages.t("Escolha como os textos e o teclado serão apresentados.", "Choose how text and keyboard settings are presented.")
            }
            Label { text: pages.t("Idioma", "Language") }
            ComboBox {
                Layout.fillWidth: true
                objectName: "language"
                Accessible.name: pages.t("Idioma", "Language")
                model: ["Português (Brasil)", "English"]
                currentIndex: pages.host.english ? 1 : 0
                onActivated: index => pages.host.english = index === 1
            }
            Label { text: pages.t("Região", "Region") }
            ComboBox {
                Layout.fillWidth: true
                Accessible.name: pages.t("Região", "Region")
                model: [pages.t("Brasil", "Brazil"), pages.t("Estados Unidos", "United States")]
                currentIndex: pages.host.region
                onActivated: index => pages.host.region = index
            }
            Label { text: pages.t("Layout do teclado", "Keyboard layout") }
            ComboBox {
                Layout.fillWidth: true
                Accessible.name: pages.t("Layout do teclado", "Keyboard layout")
                model: pages.host.realInstall ? ["Português (ABNT2)", pages.t("Inglês (EUA)", "English (US)"), pages.t("Inglês (EUA Internacional)", "English (US International)")] : ["Português (ABNT2)", pages.t("Inglês (EUA)", "English (US)")]
                currentIndex: pages.host.keyboard
                onActivated: index => pages.host.selectKeyboard(index)
            }
            FormField {
                tokens: pages.tokens
                Layout.fillWidth: true
                placeholderText: pages.t("Digite aqui para testar o teclado atual", "Type here to test the current keyboard")
                Accessible.name: placeholderText
            }
            Label {
                Layout.fillWidth: true
                text: pages.host.realInstall
                    ? (pages.host.keyboardApplied ? pages.t("Layout aplicado à sessão Live. Teste a digitação acima.", "Layout applied to the Live session. Test typing above.")
                        : pages.t("Não foi possível aplicar o layout. Selecione novamente antes de continuar.", "Could not apply the layout. Select again before continuing."))
                    : pages.t("O layout escolhido é simulado. O campo usa o teclado da sessão atual.",
                              "The selected layout is simulated. The field uses the current session keyboard.")
                color: pages.tokens.muted
                wrapMode: Text.WordWrap
                font.pixelSize: 13
            }
        }
    }
    Component {
        id: notices
        ColumnLayout {
            spacing: 16
            PageHeading {
                Layout.fillWidth: true
                tokens: pages.tokens
                iconName: "text-x-generic"
                title: pages.t("Informações legais", "Legal information")
                subtitle: pages.t("Conheça as licenças dos componentes do sistema.", "Learn about the system component licenses.")
            }
            Frame {
                Layout.fillWidth: true
                padding: 18
                background: Rectangle { radius: 12; color: pages.tokens.surface; border.color: pages.tokens.line }
                ColumnLayout {
                    width: parent.width
                    spacing: 12
                    Label {
                        text: pages.t("Componentes de código aberto", "Open-source components")
                        font.weight: Font.DemiBold
                    }
                    Label {
                        Layout.fillWidth: true
                        text: pages.t("Esta tela demonstra a apresentação dos avisos. Na mídia final, os termos exibidos virão dos componentes incluídos no build.",
                                      "This screen previews legal notices. The final media will show terms for the components included in the build.")
                        wrapMode: Text.WordWrap
                        color: pages.tokens.muted
                    }
                }
            }
        }
    }
    Component {
        id: compatibility
        ColumnLayout {
            readonly property bool blocked: pages.sim.scenario === Simulation.Incompatible
            spacing: 14
            PageHeading {
                Layout.fillWidth: true
                visible: !pages.host.inventory
                tokens: pages.tokens
                iconName: "computer"
                title: parent.blocked ? pages.t("É necessário iniciar em UEFI", "UEFI boot required")
                                     : pages.t("Computador compatível", "Computer is compatible")
                subtitle: parent.blocked
                    ? pages.t("A simulação detectou boot em modo legado. Inicie a mídia em modo UEFI para continuar.",
                              "The simulation detected legacy boot. Start the media in UEFI mode to continue.")
                    : pages.t("O perfil físico Zen 3 está disponível neste cenário.", "The physical Zen 3 profile is available in this scenario.")
            }
            Label {
                Layout.fillWidth: true
                visible: !pages.host.inventory
                text: parent.blocked ? pages.t("Bloqueado · Modo legado", "Blocked · Legacy mode")
                                     : pages.t("Verificado · UEFI e perfil de kernel K2", "Verified · UEFI and K2 kernel profile")
                color: parent.blocked ? pages.tokens.error : pages.tokens.success
                font.weight: Font.DemiBold
                wrapMode: Text.WordWrap
            }
            CheckBox {
                visible: !pages.host.inventory
                text: pages.t("Mostrar detalhes do computador", "Show computer details")
                checked: pages.host.details
                onToggled: pages.host.details = checked
            }
            Label {
                Layout.fillWidth: true
                visible: !pages.host.inventory && pages.host.details
                text: pages.t("AMD Ryzen 7 5700X · 32 GB de RAM\nNVIDIA RTX 5060 Ti · 16 GB de VRAM\nRede opcional · Instalação offline",
                              "AMD Ryzen 7 5700X · 32 GB RAM\nNVIDIA RTX 5060 Ti · 16 GB VRAM\nOptional network · Offline installation")
                wrapMode: Text.WordWrap
                color: pages.tokens.muted
            }
            PageHeading {
                Layout.fillWidth: true
                visible: !!pages.host.inventory
                tokens: pages.tokens
                iconName: "computer"
                title: pages.t("Inventário do computador", "Computer inventory")
                subtitle: {
                    const inventory = pages.host.inventory
                    if (inventory?.status === "loading")
                        return pages.t("Consultando o Prata Engine…", "Reading inventory from Prata Engine…")
                    if (inventory?.status !== "ready")
                        return pages.t("Não foi possível consultar o Prata Engine.", "Could not read inventory from Prata Engine.")
                    if (!inventory.snapshot.uefi)
                        return pages.t("A instalação requer inicialização em UEFI.", "Installation requires UEFI boot.")
                    if (!inventory.snapshot.liveMediaVerified)
                        return pages.t("A origem da mídia live não pôde ser verificada.", "The live media source could not be verified.")
                    return pages.t("UEFI e origem da mídia live verificados.", "UEFI and live media source verified.")
                }
            }
            Label {
                Layout.fillWidth: true
                visible: pages.host.inventory?.status === "ready"
                text: {
                    const inventory = pages.host.inventory?.snapshot
                    return [inventory?.cpu || inventory?.architecture, inventory?.memory].filter(value => !!value).join(" · ")
                }
                wrapMode: Text.WordWrap
                color: pages.tokens.muted
            }
            NavButton {
                visible: !!pages.host.inventory
                enabled: pages.host.inventory?.status !== "loading"
                tokens: pages.tokens
                text: pages.t("Atualizar inventário", "Refresh inventory")
                onClicked: pages.host.inventory?.refresh()
            }
        }
    }
    Component {
        id: destination
        ColumnLayout {
            id: diskList
            readonly property bool tileLayout: !pages.host.compact && width >= 510
            function moveSelection(from: int, direction: int) {
                const count = pages.host.disks.length
                let index = from + direction
                while (index >= 0 && index < count) {
                    const choice = diskCards.itemAt(index)
                    if (choice.checkable) {
                        pages.host.diskIndex = index
                        pages.host.confirmation = ""
                        choice.forceActiveFocus(Qt.TabFocusReason)
                        return
                    }
                    index += direction
                }
            }
            spacing: diskList.tileLayout ? 16 : 8
            PageHeading {
                Layout.fillWidth: true
                Layout.bottomMargin: diskList.tileLayout ? 10 : 0
                tokens: pages.tokens
                centered: true
                large: !pages.host.compact
                title: pages.host.inventory ? pages.t("Discos detectados", "Detected drives")
                                            : pages.t("Onde instalar o PrataOS?", "Where should PrataOS be installed?")
                subtitle: pages.host.inventory
                    ? pages.t("Esta consulta não altera os discos.", "This inspection does not modify drives.")
                    : diskList.tileLayout ? pages.t("Selecione um disco vazio para continuar.", "Select an empty disk to continue.") : ""
            }
            ButtonGroup { id: drives }
            GridLayout {
                Layout.alignment: Qt.AlignHCenter
                Layout.preferredWidth: Math.min(diskList.width, 560)
                columns: diskList.tileLayout ? 3 : 1
                columnSpacing: 14
                rowSpacing: 6
                uniformCellWidths: true
                visible: pages.host.disks.length > 0
                Repeater {
                    id: diskCards
                    model: pages.host.disks
                    delegate: RadioDelegate {
                        id: drive
                        required property int index
                        required property var modelData
                        Layout.fillWidth: true
                        Layout.preferredWidth: diskList.tileLayout ? 168 : 400
                        implicitHeight: diskList.tileLayout ? 200 : 46
                        padding: diskList.tileLayout ? 12 : 5
                        leftPadding: diskList.tileLayout ? 12 : 10
                        hoverEnabled: true
                        objectName: "disk-" + index
                        ButtonGroup.group: drives
                        checkable: modelData.state === "ready"
                        enabled: checkable
                        checked: index === pages.host.diskIndex
                        Accessible.name: modelData.name + ", " + modelData.size + ", " + pages.diskType(modelData) + ", " + pages.diskStatus(modelData)
                        Accessible.description: checkable ? "" : pages.t("Disco inelegível", "Ineligible disk")
                        Keys.onUpPressed: diskList.moveSelection(index, -1)
                        Keys.onDownPressed: diskList.moveSelection(index, 1)
                        Keys.onLeftPressed: diskList.moveSelection(index, -1)
                        Keys.onRightPressed: diskList.moveSelection(index, 1)
                        onClicked: {
                            if (checkable) {
                                pages.host.diskIndex = index
                                pages.host.confirmation = ""
                            }
                        }
                        background: Rectangle {
                            radius: 17
                            color: drive.checked ? pages.tokens.selection
                                 : !drive.enabled ? pages.tokens.disabledFill
                                 : drive.checkable && drive.hovered ? pages.tokens.raised
                                 : pages.tokens.dark ? pages.tokens.surface : pages.tokens.sidebar
                            border.width: drive.visualFocus || drive.checked ? 2 : 0
                            border.color: pages.tokens.focus
                        }
                        indicator: Label {
                            x: drive.width - width - 12
                            y: diskList.tileLayout ? 12 : (drive.height - height) / 2
                            visible: drive.checked || !drive.enabled
                            text: drive.checked ? "✓" : "–"
                            color: drive.checked ? pages.tokens.focus : pages.tokens.disabledInk
                            font.weight: Font.Bold
                            Accessible.ignored: true
                        }
                        contentItem: GridLayout {
                            columns: diskList.tileLayout ? 1 : 2
                            columnSpacing: 9
                            rowSpacing: 4
                            Image {
                                Layout.alignment: Qt.AlignHCenter
                                Layout.preferredWidth: diskList.tileLayout ? 136 : 53
                                Layout.preferredHeight: diskList.tileLayout ? 108 : 35
                                sourceSize.width: width * 2
                                sourceSize.height: height * 2
                                fillMode: Image.PreserveAspectFit
                                opacity: drive.checkable ? 1 : 0.65
                                source: pages.diskArtwork(drive.modelData)
                            }
                            ColumnLayout {
                                Layout.fillWidth: true
                                Layout.rightMargin: diskList.tileLayout ? 0 : 20
                                spacing: 2
                                Label {
                                    Layout.fillWidth: true
                                    horizontalAlignment: diskList.tileLayout ? Text.AlignHCenter : Text.AlignLeft
                                    text: drive.modelData.name
                                    color: pages.tokens.ink
                                    font.weight: Font.DemiBold
                                    elide: Text.ElideRight
                                    Accessible.ignored: true
                                }
                                Label {
                                    Layout.fillWidth: true
                                    horizontalAlignment: diskList.tileLayout ? Text.AlignHCenter : Text.AlignLeft
                                    text: drive.modelData.size + " · " + pages.diskType(drive.modelData)
                                          + (diskList.tileLayout ? "" : " · " + pages.diskStatus(drive.modelData))
                                    color: pages.tokens.muted
                                    font.pixelSize: 12
                                    elide: Text.ElideRight
                                    Accessible.ignored: true
                                }
                                Label {
                                    visible: diskList.tileLayout
                                    Layout.fillWidth: true
                                    horizontalAlignment: diskList.tileLayout ? Text.AlignHCenter : Text.AlignLeft
                                    text: pages.diskStatus(drive.modelData)
                                    color: pages.tokens.muted
                                    font.pixelSize: 12
                                    elide: Text.ElideRight
                                    Accessible.ignored: true
                                }
                            }
                        }
                    }
                }
            }
            Frame {
                Layout.fillWidth: true
                visible: pages.host.disks.length === 0
                padding: 14
                background: Rectangle { radius: 14; color: pages.tokens.sidebar }
                Label {
                    width: parent.width
                    horizontalAlignment: Text.AlignHCenter
                    text: !pages.host.inventory
                        ? pages.t("Nenhum disco encontrado. Escolha outro cenário em Opções.",
                                  "No disks found. Choose another scenario in Options.")
                        : pages.host.inventory.status === "ready"
                            ? pages.t("Nenhum disco encontrado.", "No drives found.")
                            : pages.t("Volte à compatibilidade para atualizar o inventário.",
                                      "Go back to compatibility to refresh the inventory.")
                    wrapMode: Text.WordWrap
                    color: pages.tokens.muted
                }
            }
            Label {
                Layout.fillWidth: true
                visible: pages.host.disk !== null
                horizontalAlignment: Text.AlignHCenter
                text: pages.t("Identificador", "Identifier") + " · " + (pages.host.disk?.key ?? "")
                color: pages.tokens.muted
                font.pixelSize: 13
            }
        }
    }
    Component {
        id: options
        ColumnLayout {
            spacing: 12
            PageHeading {
                Layout.fillWidth: true
                tokens: pages.tokens
                iconName: "preferences-system"
                title: pages.t("Instalação automática", "Automatic installation")
                subtitle: pages.t("Defina o nome do computador antes de revisar a instalação.", "Name the computer before reviewing the installation.")
            }
            Label { text: pages.t("Nome do computador", "Computer name") }
            FormField {
                id: computerName
                tokens: pages.tokens
                Layout.fillWidth: true
                objectName: "hostname"
                Accessible.name: pages.t("Nome do computador", "Computer name")
                text: pages.host.hostname
                maximumLength: 63
                validationMessage: text.length > 0 && !pages.host.hostnameValid
                    ? pages.t("Use letras, números e hífens entre caracteres.", "Use letters, numbers and hyphens between characters.") : ""
                onTextEdited: pages.host.hostname = text
            }
            Label {
                Layout.fillWidth: true
                text: computerName.validationMessage || pages.t("Use letras, números e hífens. Comece e termine com uma letra ou número.",
                              "Use letters, digits and hyphens. Begin and end with a letter or digit.")
                wrapMode: Text.WordWrap
                font.pixelSize: 13
                color: computerName.validationMessage ? pages.tokens.error : pages.tokens.muted
            }
            Label { visible: pages.host.realInstall; text: pages.t("Nome completo", "Full name") }
            FormField {
                visible: pages.host.realInstall
                Layout.fillWidth: true
                tokens: pages.tokens
                objectName: "fullName"
                Accessible.name: pages.t("Nome completo", "Full name")
                maximumLength: 60
                text: pages.host.fullName
                onTextEdited: pages.host.fullName = text
                validationMessage: text.length > 0 && !pages.host.fullNameValid
                    ? pages.t("Use um nome sem vírgulas, dois-pontos ou espaços nas extremidades.", "Use a name without commas, colons or leading/trailing spaces.") : ""
            }
            Label {
                visible: pages.host.realInstall
                Layout.fillWidth: true
                wrapMode: Text.WordWrap
                color: pages.tokens.muted
                text: pages.t("Este nome será usado na tela de login.", "This name will be used on the login screen.")
            }
            Label { visible: pages.host.qa; text: pages.t("Nome da conta", "Account name") }
            FormField {
                visible: pages.host.qa
                Layout.fillWidth: true
                tokens: pages.tokens
                objectName: "installUser"
                Accessible.name: pages.t("Nome da conta", "Account name")
                maximumLength: 31
                text: pages.host.installUser
                onTextEdited: pages.host.installUser = text
                validationMessage: text.length > 0 && !pages.host.qaUserValid
                    ? pages.t("Use um nome de conta válido, diferente de root.", "Use a valid account name other than root.") : ""
            }
            Label {
                Layout.fillWidth: true
                Layout.topMargin: 10
                text: pages.t("Layout de armazenamento", "Storage layout")
                font.weight: Font.DemiBold
            }
            Label {
                Layout.fillWidth: true
                text: pages.host.realInstall
                    ? pages.t("GPT · Partição EFI de 2,15 GB · Btrfs no espaço restante", "GPT · 2.15 GB EFI partition · Btrfs in the remaining space")
                    : pages.t("GPT · Partição EFI de 2 GiB · Btrfs no espaço restante", "GPT · 2 GiB EFI partition · Btrfs in the remaining space")
                wrapMode: Text.WordWrap
                color: pages.tokens.muted
            }
        }
    }
    Component {
        id: productionReview
        ColumnLayout {
            id: realForm
            spacing: 9
            readonly property var reviewed: pages.host.productionReview
            readonly property bool valid: consent.checked && userSecret.text.length > 0
                && rootSecret.text.length > 0 && userSecret.text !== rootSecret.text
            property bool pending: false
            property bool localRejected: false
            onValidChanged: pages.host.qaCredentialsValid = valid
            Component.onCompleted: pages.host.qaCredentialsValid = valid
            Component.onDestruction: {
                pages.host.qaCredentialsValid = false
                if (pending) {
                    pending = false
                    pages.host.productionPreparing = false
                    pages.host.installClient?.discardReview()
                }
            }
            function clearSecrets() { userSecret.clear(); rootSecret.clear() }
            function rejectPreparation() {
                pending = false
                pages.host.productionPreparing = false
                clearSecrets()
                consent.checked = false
                localRejected = true
                pages.host.installClient.discardReview()
            }
            function submit(): bool {
                if (pending || !valid || !pages.host.productionTargetValid || pages.host.qaStarted) return false
                localRejected = false
                pending = true
                pages.host.productionPreparing = true
                // Create the fresh single-use plan only after explicit confirmation.
                const accepted = pages.host.installClient.prepare(reviewed.deviceId,
                    reviewed.sizeBytes, reviewed.hostname, reviewed.user, reviewed.fullName, reviewed.keyboard)
                if (!accepted) rejectPreparation()
                else Qt.callLater(realForm.processPlan)
                // Advance only after StartInstall has actually been sent.
                return false
            }
            function processPlan() {
                if (!pending || pages.host.page !== 6) return
                const status = pages.host.qaStatus
                if (status === "preparing") return
                const plan = pages.host.installClient.review
                if (status !== "ready" || !valid || !pages.host.productionTargetValid
                        || plan.deviceId !== reviewed.deviceId || plan.sizeBytes !== reviewed.sizeBytes
                        || plan.model !== reviewed.model || plan.hostname !== reviewed.hostname
                        || plan.user !== reviewed.user || plan.fullName !== reviewed.fullName
                        || plan.keyboard !== reviewed.keyboard || !plan.confirmation) {
                    rejectPreparation()
                    return
                }
                // InstallClient independently validates the canonical phrase and the
                // full layout, pins the D-Bus owner and seals the credentials.
                pending = false
                const sent = pages.host.installClient.startFromUi(plan.confirmation, userSecret.text, rootSecret.text)
                clearSecrets()
                pages.host.productionPreparing = false
                if (!sent) { rejectPreparation(); return }
                pages.host.qaStarted = true
                pages.host.navigate(7)
                pages.host.finishQaIfTerminal()
            }
            Connections {
                target: pages.host.installClient
                function onChanged() { if (realForm.pending) Qt.callLater(realForm.processPlan) }
            }
            PageHeading {
                Layout.fillWidth: true
                tokens: pages.tokens
                title: pages.t("Apagar disco e instalar PrataOS?", "Erase disk and install PrataOS?")
                subtitle: pages.t("Confira o destino e defina senhas diferentes para a conta e root.", "Review the target and set different account and root passwords.")
            }
            Label {
                Layout.fillWidth: true
                textFormat: Text.PlainText
                wrapMode: Text.WrapAnywhere
                text: (realForm.reviewed.model || "") + " · "
                    + (Number(realForm.reviewed.sizeBytes || 0) / 1e9).toLocaleString(Qt.locale(), "f", 2) + " GB\n"
                    + (realForm.reviewed.deviceId || "") + "\n"
                    + (realForm.reviewed.hostname || "") + " · " + (realForm.reviewed.fullName || "")
                    + " (" + (realForm.reviewed.user || "") + ")" + "\n"
                    + pages.t("Teclado: ", "Keyboard: ") + ({"br": "Português (ABNT2)",
                        "us": pages.t("Inglês (EUA)", "English (US)"),
                        "us-intl": pages.t("Inglês (EUA Internacional)", "English (US International)")}[realForm.reviewed.keyboard] || "")
            }
            Label {
                Layout.fillWidth: true
                wrapMode: Text.WordWrap
                text: pages.t("GPT · EFI de 2,15 GB · Btrfs no restante do disco", "GPT · 2.15 GB EFI · Btrfs on the remaining disk")
            }
            Label {
                Layout.fillWidth: true
                wrapMode: Text.WordWrap
                color: pages.tokens.warning
                text: pages.t("Todos os dados neste disco serão apagados permanentemente.", "All data on this disk will be permanently erased.")
            }
            CheckBox {
                id: consent
                objectName: "productionConsent"
                Layout.fillWidth: true
                enabled: !realForm.pending
                text: pages.t("Confirmo que os dados serão apagados.", "I confirm that the data will be erased.")
                Accessible.name: text
                // Keep native keyboard and screen-reader behavior; wrap the label.
                contentItem: Text {
                    text: consent.text
                    color: pages.tokens.ink
                    font: consent.font
                    wrapMode: Text.WordWrap
                    leftPadding: consent.indicator.width + consent.spacing
                    verticalAlignment: Text.AlignVCenter
                }
            }
            Label { text: pages.t("Senha do usuário", "User password") }
            FormField {
                id: userSecret
                Layout.fillWidth: true
                enabled: !realForm.pending
                tokens: pages.tokens
                objectName: "qaUserPassword"
                Accessible.name: pages.t("Senha do usuário", "User password")
                echoMode: TextInput.Password
                inputMethodHints: Qt.ImhHiddenText | Qt.ImhSensitiveData | Qt.ImhNoPredictiveText
                maximumLength: 1024
            }
            Label { text: pages.t("Senha de root", "Root password") }
            FormField {
                id: rootSecret
                Layout.fillWidth: true
                enabled: !realForm.pending
                tokens: pages.tokens
                objectName: "qaRootPassword"
                Accessible.name: pages.t("Senha de root", "Root password")
                echoMode: TextInput.Password
                inputMethodHints: Qt.ImhHiddenText | Qt.ImhSensitiveData | Qt.ImhNoPredictiveText
                maximumLength: 1024
            }
            Label {
                Layout.fillWidth: true
                visible: realForm.localRejected || !pages.host.productionTargetValid
                color: pages.tokens.error
                wrapMode: Text.WordWrap
                text: !pages.host.productionTargetValid
                    ? pages.t("O destino mudou ou não está disponível. Volte e revise a seleção.", "The target changed or is unavailable. Go back and review your selection.")
                    : pages.t("Não foi possível preparar ou iniciar o plano. Revise os dados antes de confirmar novamente.", "Could not prepare or start the plan. Review the details before confirming again.")
            }
        }
    }
    Component {
        id: qaReview
        ColumnLayout {
            id: qaForm
            spacing: 9
            readonly property var plan: pages.host.installClient?.review ?? ({})
            readonly property bool ready: pages.host.qaStatus === "ready"
            readonly property bool valid: ready && userSecret.text.length > 0 && rootSecret.text.length > 0
                                           && userSecret.text !== rootSecret.text
            property bool localRejected: false
            onValidChanged: pages.host.qaCredentialsValid = valid
            Component.onCompleted: pages.host.qaCredentialsValid = valid
            Component.onDestruction: pages.host.qaCredentialsValid = false
            function clearSecrets() { userSecret.clear(); rootSecret.clear() }
            function submit(): bool {
                if (!valid || !pages.host.qaConfirmationMatches) return false
                const accepted = pages.host.installClient.startFromUi(pages.host.confirmation, userSecret.text, rootSecret.text)
                clearSecrets()
                localRejected = !accepted
                return accepted
            }
            Connections {
                target: pages.host.installClient
                function onChanged() { if (!qaForm.ready) qaForm.clearSecrets() }
            }
            PageHeading {
                Layout.fillWidth: true
                tokens: pages.tokens
                title: pages.host.realInstall ? pages.t("Revisão da instalação", "Installation review") : pages.t("Revisão de instalação QA", "QA installation review")
                subtitle: qaForm.ready ? (pages.host.realInstall
                    ? pages.t("Confira o destino, digite a frase exata e defina senhas diferentes para a conta e root.", "Check the target, enter the exact phrase and set different account and root passwords.")
                    : pages.t("Confira o destino e digite a frase exata. Use senhas fictícias.", "Check the target and enter the exact phrase. Use fictional passwords."))
                    : pages.host.qaStatus === "preparing" ? pages.t("Preparando plano…", "Preparing plan…")
                    : pages.host.qaStatus === "expired" ? pages.t("Plano expirado. Volte às opções.", "Plan expired. Go back to options.")
                    : pages.t("Plano indisponível. Volte às opções.", "Plan unavailable. Go back to options.")
            }
            Label {
                Layout.fillWidth: true
                visible: qaForm.ready
                objectName: "qaPlanDetails"
                textFormat: Text.PlainText
                wrapMode: Text.WrapAnywhere
                text: (qaForm.plan.model || "") + "\n" + (qaForm.plan.deviceId || "") + " · "
                    + (qaForm.plan.sizeBytes ?? "") + " B\nEFI: " + (qaForm.plan.espBytes ?? "") + " B\n"
                    + (qaForm.plan.layout?.join(" · ") ?? "") + "\n" + (qaForm.plan.hostname || "") + " · " + (qaForm.plan.user || "")
            }
            Label {
                Layout.fillWidth: true
                visible: qaForm.ready
                color: pages.tokens.warning
                wrapMode: Text.WordWrap
                text: pages.host.realInstall
                    ? pages.t("ATENÇÃO: todos os dados do disco selecionado serão apagados. Não desligue o computador durante a instalação.", "WARNING: all data on the selected disk will be erased. Do not power off during installation.")
                    : pages.t("Na instalação real, este destino será formatado. Este ensaio não grava discos.", "A real installation would format this target. This test does not write disks.")
            }
            Label {
                Layout.fillWidth: true
                visible: qaForm.ready
                textFormat: Text.PlainText
                objectName: "qaPhrase"
                wrapMode: Text.WrapAnywhere
                text: qaForm.plan.confirmation || ""
            }
            FormField {
                Layout.fillWidth: true
                visible: qaForm.ready
                tokens: pages.tokens
                objectName: "qaConfirmation"
                Accessible.name: pages.t("Frase de confirmação", "Confirmation phrase")
                placeholderText: Accessible.name
                text: pages.host.confirmation
                onTextEdited: pages.host.confirmation = text
            }
            Label { visible: qaForm.ready; text: (pages.host.realInstall ? pages.t("Senha do usuário", "User password") : pages.t("Senha fictícia do usuário", "Fictional user password")) }
            FormField {
                id: userSecret
                Layout.fillWidth: true
                visible: qaForm.ready
                tokens: pages.tokens
                objectName: "qaUserPassword"
                Accessible.name: (pages.host.realInstall ? pages.t("Senha do usuário", "User password") : pages.t("Senha fictícia do usuário", "Fictional user password"))
                echoMode: TextInput.Password
                inputMethodHints: Qt.ImhHiddenText | Qt.ImhSensitiveData | Qt.ImhNoPredictiveText
                maximumLength: 1024
            }
            Label { visible: qaForm.ready; text: (pages.host.realInstall ? pages.t("Senha de root", "Root password") : pages.t("Senha fictícia de root", "Fictional root password")) }
            FormField {
                id: rootSecret
                Layout.fillWidth: true
                visible: qaForm.ready
                tokens: pages.tokens
                objectName: "qaRootPassword"
                Accessible.name: (pages.host.realInstall ? pages.t("Senha de root", "Root password") : pages.t("Senha fictícia de root", "Fictional root password"))
                echoMode: TextInput.Password
                inputMethodHints: Qt.ImhHiddenText | Qt.ImhSensitiveData | Qt.ImhNoPredictiveText
                maximumLength: 1024
            }
            Label {
                Layout.fillWidth: true
                visible: qaForm.ready && qaForm.localRejected
                color: pages.tokens.error
                wrapMode: Text.WordWrap
                text: pages.t("Credenciais ou confirmação recusadas localmente. Revise os campos.", "Credentials or confirmation rejected locally. Review the fields.")
            }
        }
    }
    Component {
        id: qaProgress
        ColumnLayout {
            spacing: 10
            PageHeading {
                Layout.fillWidth: true
                tokens: pages.tokens
                title: pages.host.realInstall ? pages.t("Instalando o PrataOS", "Installing PrataOS") : pages.t("Execução de QA", "QA execution")
                subtitle: pages.host.qaStatus === "starting" ? pages.t("Aguardando resposta do serviço…", "Waiting for service reply…")
                    : (pages.host.realInstall
                       ? pages.t("Acompanhando as fases do instalador. Não desligue o computador.", "Tracking installer phases. Do not power off.")
                       : pages.t("Acompanhando as fases informadas pelo serviço de QA.", "Tracking phases reported by the QA service."))
            }
            Label {
                Layout.fillWidth: true
                objectName: "qaPhaseCount"
                text: pages.t("Fases recebidas: %1 de 7", "Phases received: %1 of 7").arg((pages.host.installClient?.phases ?? []).length)
                wrapMode: Text.WordWrap
            }
            Repeater {
                model: pages.host.installClient?.phases ?? []
                delegate: Label {
                    required property string modelData
                    Layout.fillWidth: true
                    text: pages.phaseLabel(modelData)
                    wrapMode: Text.WordWrap
                }
            }
        }
    }
    Component {
        id: qaResult
        ColumnLayout {
            spacing: 10
            PageHeading {
                Layout.fillWidth: true
                tokens: pages.tokens
                title: {
                    switch (pages.host.qaStatus) {
                    case "succeeded": return pages.host.realInstall ? pages.t("Instalação concluída", "Installation complete") : pages.t("QA concluído", "QA complete")
                    case "rejected": return pages.t("Solicitação recusada", "Request rejected")
                    case "failed": return pages.host.realInstall ? pages.t("Falha na instalação", "Installation failed") : pages.t("Execução QA falhou", "QA execution failed")
                    default: return pages.t("Resultado indeterminado", "Indeterminate result")
                    }
                }
                subtitle: pages.host.qaStatus === "succeeded"
                    ? (pages.host.realInstall
                       ? pages.t("O serviço confirmou as sete fases da instalação. Feche o instalador. O boot do sistema instalado ainda deve ser verificado.", "The service confirmed all seven installation phases. Close the installer. Boot of the installed system still needs verification.")
                       : pages.t("O serviço confirmou as sete fases. Nenhuma instalação real foi executada.", "The service confirmed all seven phases. No real installation was performed."))
                    : (pages.host.realInstall
                       ? pages.t("Não reinicie nem repita a operação. O destino pode estar parcialmente modificado. Verifique o estado antes de prosseguir.", "Do not reboot or retry the operation. The target may be partially modified. Verify its state before proceeding.")
                       : pages.t("Não reinicie nem repita a operação automaticamente. Encerre este ensaio.", "Do not reboot or automatically retry the operation. Close this test."))
            }
            Label {
                Layout.fillWidth: true
                objectName: "qaResultCode"
                wrapMode: Text.WordWrap
                visible: !pages.host.realInstall || (pages.host.qaStatus !== "succeeded")
                text: pages.host.installClient?.errorCode || pages.host.qaStatus
            }
        }
    }
    Component {
        id: engineReview
        ColumnLayout {
            id: backendReview
            readonly property var plan: pages.host.inventory?.review ?? ({})
            readonly property string status: pages.host.inventory?.reviewStatus ?? "unavailable"
            spacing: 11
            PageHeading {
                Layout.fillWidth: true
                Layout.bottomMargin: 5
                tokens: pages.tokens
                centered: true
                artwork: "icons/review-illustration.svg"
                artworkSize: pages.host.compact ? 65 : 108
                title: backendReview.status === "simulated"
                    ? pages.t("Simulação concluída", "Simulation complete")
                    : pages.t("Revise o plano", "Review the plan")
                onSubtitleChanged: {
                    if (subtitle.length)
                        Accessible.announce(subtitle)
                }
                subtitle: {
                    switch (backendReview.status) {
                    case "loading": return pages.t("Preparando o plano…", "Preparing the plan…")
                    case "ready": return pages.t("O plano vale por até %1 s.", "The plan is valid for up to %1 seconds.")
                                      .arg(backendReview.plan.validForSeconds)
                    case "expired": return pages.t("O plano expirou. Atualize a revisão.", "The plan expired. Refresh the review.")
                    case "testing": return pages.t("Aguardando a autorização e o pré-voo.", "Waiting for authorization and preflight.")
                    case "simulated": return pages.t("O pré-voo foi concluído. Nenhum disco foi alterado.",
                                                    "Preflight is complete. No drives were changed.")
                    case "cancelled": return pages.t("A autorização foi cancelada. Gere um novo plano para tentar de novo.",
                                                    "Authorization was cancelled. Generate a new plan to try again.")
                    case "rejected": return pages.t("A autorização ou o destino foi recusado. Gere um novo plano para tentar de novo.",
                                                   "Authorization or the destination was rejected. Generate a new plan to try again.")
                    case "unconfirmed": return pages.t("O Engine não devolveu um resultado. Atualize o inventário antes de tentar novamente.",
                                                      "The Engine returned no result. Refresh the inventory before trying again.")
                    case "failed": return pages.t("O Engine não concluiu a simulação. Gere um novo plano para tentar de novo.",
                                                 "The Engine could not complete the simulation. Generate a new plan to try again.")
                    default: return pages.t("Plano indisponível. Volte ao destino ou atualize a revisão.",
                                            "Plan unavailable. Go back to destination or refresh the review.")
                    }
                }
            }
            Frame {
                Layout.fillWidth: true
                visible: backendReview.status === "ready"
                padding: 16
                background: Rectangle { radius: 16; color: pages.tokens.dark ? pages.tokens.surface : pages.tokens.sidebar }
                ColumnLayout {
                    width: parent.width
                    spacing: 7
                    Label {
                        Layout.fillWidth: true
                        objectName: "engineReviewDisk"
                        text: (backendReview.plan.model || backendReview.plan.deviceId || "") + "  ·  " + (backendReview.plan.size || "")
                        font.pixelSize: 17
                        font.weight: Font.DemiBold
                        wrapMode: Text.WrapAnywhere
                    }
                    Label {
                        Layout.fillWidth: true
                        text: backendReview.plan.deviceId || ""
                        wrapMode: Text.WrapAnywhere
                        color: pages.tokens.muted
                    }
                    Label {
                        Layout.fillWidth: true
                        objectName: "engineReviewLayout"
                        text: [backendReview.plan.esp ? pages.t("Partição EFI · %1", "EFI partition · %1").arg(backendReview.plan.esp) : "",
                               backendReview.plan.layout?.join(" · ") ?? ""].filter(value => !!value).join("\n")
                        wrapMode: Text.Wrap
                        color: pages.tokens.muted
                    }
                    Label {
                        Layout.fillWidth: true
                        objectName: "engineReviewConfirmation"
                        text: pages.t("Frase de confirmação", "Confirmation phrase") + "\n" + (backendReview.plan.confirmation || "")
                        wrapMode: Text.WrapAnywhere
                    }
                }
            }
            FormField {
                id: engineConfirmationField
                Layout.fillWidth: true
                visible: backendReview.status === "ready"
                tokens: pages.tokens
                objectName: "engineConfirmation"
                Accessible.name: pages.t("Digite a frase de confirmação", "Enter the confirmation phrase")
                placeholderText: Accessible.name
                text: pages.host.confirmation
                validationMessage: visible && text.length >= (backendReview.plan.confirmation?.length ?? 1)
                                   && !pages.host.engineConfirmationMatches
                    ? pages.t("A frase não confere.", "The phrase does not match.") : ""
                onTextEdited: pages.host.confirmation = text
            }
            Label {
                Layout.fillWidth: true
                visible: engineConfirmationField.validationMessage.length > 0
                text: engineConfirmationField.validationMessage
                color: pages.tokens.error
                wrapMode: Text.WordWrap
            }
            NavButton {
                Layout.alignment: Qt.AlignHCenter
                objectName: "retryEngineReview"
                visible: backendReview.status !== "ready" && backendReview.status !== "loading"
                         && backendReview.status !== "testing" && backendReview.status !== "simulated"
                         && backendReview.status !== "unconfirmed"
                         && pages.host.disk?.state === "ready"
                tokens: pages.tokens
                text: pages.t("Atualizar revisão", "Refresh review")
                onClicked: pages.host.inventory.prepare(pages.host.disk.key)
            }
        }
    }
    Component {
        id: review
        ColumnLayout {
            spacing: 11
            PageHeading {
                Layout.fillWidth: true
                Layout.bottomMargin: 5
                tokens: pages.tokens
                centered: true
                artwork: "icons/review-illustration.svg"
                artworkSize: pages.host.compact ? 65 : 108
                title: pages.t("Revise a instalação", "Review the installation")
            }
            Frame {
                Layout.fillWidth: true
                padding: 16
                background: Rectangle { radius: 16; color: pages.tokens.dark ? pages.tokens.surface : pages.tokens.sidebar }
                ColumnLayout {
                    width: parent.width
                    spacing: 7
                    Label {
                        Layout.fillWidth: true
                        text: (pages.host.disk?.name ?? "—") + "  ·  " + (pages.host.disk?.size ?? "—")
                        font.pixelSize: 17
                        font.weight: Font.DemiBold
                    }
                    Label {
                        Layout.fillWidth: true
                        text: "PrataOS Full · " + pages.host.hostname + " · Zen 3 / K2 + K0"
                        wrapMode: Text.WordWrap
                        color: pages.tokens.muted
                    }
                    Label {
                        Layout.fillWidth: true
                        text: pages.t("Instalação offline · GPT · EFI 2 GiB · Btrfs", "Offline installation · GPT · EFI 2 GiB · Btrfs")
                        wrapMode: Text.WordWrap
                        color: pages.tokens.muted
                    }
                }
            }
            Label {
                Layout.fillWidth: true
                text: pages.t("A instalação real formatará este disco.", "A real installation will format this disk.")
                color: pages.tokens.warning
                font.weight: Font.DemiBold
                wrapMode: Text.WordWrap
            }
            Label {
                Layout.fillWidth: true
                text: pages.t("Digite o final do identificador", "Enter the end of the identifier") + " · " + (pages.host.disk?.key ?? "—")
                wrapMode: Text.WordWrap
            }
            FormField {
                id: confirmationField
                tokens: pages.tokens
                Layout.preferredWidth: 148
                objectName: "confirmation"
                Accessible.name: pages.t("Final do identificador do disco", "End of the disk identifier")
                maximumLength: 4
                validationMessage: text.length === maximumLength && !pages.host.confirmationMatches
                    ? pages.t("O identificador não confere.", "The identifier does not match.") : ""
                text: pages.host.confirmation
                onTextEdited: pages.host.confirmation = text
            }
            Label {
                Layout.fillWidth: true
                visible: confirmationField.validationMessage.length > 0
                text: confirmationField.validationMessage
                color: pages.tokens.error
                font.pixelSize: 13
                wrapMode: Text.WordWrap
            }
        }
    }
    Component {
        id: progressPage
        ColumnLayout {
            spacing: 9
            PageHeading {
                Layout.fillWidth: true
                tokens: pages.tokens
                brand: true
                large: !pages.host.compact
                centered: true
                artworkSize: pages.host.compact ? 72 : 140
                title: pages.sim.disconnected ? pages.t("Reconectando à simulação", "Reconnecting to the simulation")
                    : pages.t("Instalando o PrataOS", "Installing PrataOS")
            }
            Image {
                Layout.alignment: Qt.AlignHCenter
                Layout.topMargin: 5
                Layout.preferredWidth: pages.host.compact ? 50 : 76
                Layout.preferredHeight: pages.host.compact ? 40 : 62
                source: pages.diskArtwork(pages.host.disk)
                sourceSize.width: width * 2
                sourceSize.height: height * 2
                fillMode: Image.PreserveAspectFit
            }
            Label {
                Layout.alignment: Qt.AlignHCenter
                text: (pages.host.disk?.name ?? "—") + " · " + (pages.host.disk?.size ?? "—")
                font.weight: Font.DemiBold
                font.pixelSize: 13
            }
            ProgressBar {
                id: bar
                Layout.alignment: Qt.AlignHCenter
                Layout.topMargin: 8
                Layout.preferredWidth: Math.min(parent.width, 352)
                Layout.preferredHeight: 6
                padding: 0
                value: pages.sim.progress
                indeterminate: pages.sim.indeterminate
                Accessible.name: pages.t("Progresso simulado", "Simulated progress")
                background: Rectangle {
                    radius: height / 2
                    color: pages.tokens.dark ? pages.tokens.line : "#dedede"
                }
                contentItem: Item {
                    id: track
                    clip: true
                    property real phase: 0
                    Rectangle {
                        height: track.height
                        radius: height / 2
                        width: bar.indeterminate ? track.width * 0.28 : track.width * bar.visualPosition
                        x: bar.indeterminate ? (pages.host.lessMotion ? (track.width - width) / 2
                              : track.phase * (track.width + width) - width) : 0
                        color: pages.tokens.accent
                    }
                    NumberAnimation on phase {
                        from: 0
                        to: 1
                        duration: 1450
                        loops: Animation.Infinite
                        running: bar.indeterminate && !pages.host.lessMotion
                    }
                }
            }
            Label {
                Layout.fillWidth: true
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.WordWrap
                color: pages.tokens.muted
                text: pages.sim.disconnected ? pages.t("Consultando o estado da instalação…", "Checking installation status…")
                    : [pages.t("Verificando os arquivos…", "Verifying files…"), pages.t("Preparando o disco…", "Preparing the disk…"),
                       pages.t("Copiando o sistema…", "Copying the system…"), pages.t("Verificando a inicialização…", "Checking startup…")][pages.sim.stage]
            }
            CheckBox {
                Layout.alignment: Qt.AlignHCenter
                text: pages.t("Mostrar detalhes", "Show details")
                checked: pages.host.details
                onToggled: pages.host.details = checked
            }
            Label {
                Layout.fillWidth: true
                visible: pages.host.details
                text: pages.t("Origem dos eventos: cenário de demonstração.", "Event source: demonstration scenario.")
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.WordWrap
                color: pages.tokens.muted
            }
        }
    }
    Component {
        id: result
        ColumnLayout {
            spacing: 14
            PageHeading {
                Layout.fillWidth: true
                tokens: pages.tokens
                centered: true
                large: !pages.host.compact
                artwork: pages.sim.outcome === "success" ? "icons/success-illustration.svg" : ""
                artworkSize: pages.sim.outcome === "success" ? (pages.host.compact ? 88 : 156) : 70
                iconName: pages.sim.outcome === "success" ? "" : "dialog-warning"
                title: {
                    switch (pages.sim.outcome) {
                    case "success": return pages.t("Instalação simulada concluída", "Simulated installation complete")
                    case "cancelled": return pages.t("Simulação cancelada", "Simulation cancelled")
                    case "interrupted": return pages.t("Instalação simulada interrompida", "Simulated installation interrupted")
                    default: return pages.t("A instalação simulada falhou", "The simulated installation failed")
                    }
                }
                subtitle: pages.sim.outcome === "success"
                    ? pages.t("No fluxo real, retire a mídia ao reiniciar.", "In the real flow, remove the media when restarting.")
                    : pages.sim.outcome === "cancelled"
                        ? pages.t("A simulação terminou durante a verificação.", "The simulation ended during verification.")
                        : pages.t("A simulação parou durante a implantação do Stage 4. Revise o destino antes de tentar novamente.",
                                  "The simulation stopped while deploying Stage 4. Review the destination before retrying.")
            }
            CheckBox {
                Layout.alignment: Qt.AlignHCenter
                visible: pages.sim.outcome !== "success"
                text: pages.t("Mostrar diagnóstico", "Show diagnostics")
                checked: pages.host.details
                onToggled: pages.host.details = checked
            }
            Label {
                Layout.fillWidth: true
                visible: pages.host.details
                text: pages.t("Resultado simulado", "Simulated outcome") + " · " + pages.sim.outcome
                horizontalAlignment: Text.AlignHCenter
                color: pages.tokens.muted
            }
        }
    }
}
