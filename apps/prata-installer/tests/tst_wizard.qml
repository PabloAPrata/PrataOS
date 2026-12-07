import QtQuick
import QtQuick.Controls
import QtTest
import "../Prata/Installer"

Item {
    id: suite
    width: 960
    height: 640
    Wizard {
        id: wizard
        anchors.fill: parent
    }
    QtObject {
        id: engineInventory
        property string status: "unavailable"
        property var snapshot: ({})
        property string reviewStatus: "idle"
        property var review: ({})
        property string requestedDevice: ""
        property string submittedConfirmation: ""
        signal changed()
        function publish(nextStatus, data) {
            clearReview()
            status = nextStatus
            snapshot = data
            changed()
        }
        function prepare(device) {
            requestedDevice = device
            review = ({})
            reviewStatus = "loading"
        }
        function clearReview() {
            review = ({})
            reviewStatus = "idle"
        }
        function startTest(phrase) {
            submittedConfirmation = phrase
            review = ({})
            reviewStatus = "testing"
        }
    }

    QtObject {
        id: qaClient
        property string status: "idle"
        property var review: ({})
        property var phases: []
        property string errorCode: ""
        property int starts: 0
        signal changed()
        function applyKeyboard(index) { return index >= 0 && index <= 2 }
        function prepare(device, size, hostname, user, fullName, keyboard) {
            review = {deviceId: device, sizeBytes: size, espBytes: 2147483648,
                model: "QA virtual fixture", hostname: hostname, user: user, fullName: fullName, keyboard: keyboard,
                confirmation: "FORMATAR " + device + " " + size, layout: ["gpt", "fat32", "btrfs"]}
            status = "ready"
            changed()
            return true
        }
        function discardReview() {
            if (status === "starting" || status === "running") return
            status = "idle"
            review = ({})
            changed()
        }
        function startFromUi(phrase, userSecret, rootSecret) {
            if (status !== "ready" || phrase !== review.confirmation || userSecret !== "qa-user" || rootSecret !== "qa-root") return false
            starts++
            review = ({})
            status = "starting"
            changed()
            return true
        }
        function publish(next, history, code) {
            phases = history
            errorCode = code
            status = next
            changed()
        }
    }

    TestCase {
        name: "PrataWizard"
        when: windowShown

        function init() {
            failOnWarning(/(QML|Binding loop|TypeError|ReferenceError|Unable to assign|Cannot read property|Cannot open)/)
            wizard.simulation.timer.stop()
            wizard.simulation.scenario = Simulation.Normal
            wizard.simulation.tickInterval = 40
            wizard.simulation.outcome = ""
            wizard.simulation.tick = 0
            wizard.installClient = null
            wizard.productionInstall = false
            wizard.qaStarted = false
            wizard.productionPreparing = false
            wizard.productionReview = ({})
            wizard.qaCredentialsValid = false
            wizard.installUser = ""
            wizard.fullName = ""
            wizard.keyboardApplied = false
            qaClient.status = "idle"
            qaClient.review = ({})
            qaClient.phases = []
            qaClient.errorCode = ""
            qaClient.starts = 0
            wizard.setup = false
            wizard.inventory = null
            wizard.english = false
            wizard.themeMode = 1
            wizard.lessMotion = true
            wizard.hostname = "prata"
            suite.width = 960
            suite.height = 640
            wizard.reset()
            wait(0)
        }

        function next() {
            verify(wizard.primaryButton.enabled)
            mouseClick(wizard.primaryButton)
            wait(0)
        }

        function fill(name, value) {
            const field = findChild(wizard, name)
            verify(field !== null, name)
            field.forceActiveFocus()
            field.selectAll()
            for (const character of value)
                keyClick(character)
        }

        function selectDisk() {
            wizard.setPage(4)
            wait(0)
            mouseClick(findChild(wizard, "disk-0"))
            compare(wizard.diskIndex, 0)
        }

        function confirmPlan() {
            selectDisk()
            next()
            next()
            fill("confirmation", "64F2")
            verify(wizard.primaryButton.enabled)
        }

        function test_navigationAndConfirmation() {
            wizard.primaryButton.forceActiveFocus(Qt.TabFocusReason)
            keyClick(Qt.Key_Space)
            compare(wizard.page, 1)
            next()
            next()
            next()
            compare(wizard.page, 4)
            verify(!wizard.primaryButton.enabled)
            mouseClick(findChild(wizard, "disk-2"))
            compare(wizard.diskIndex, -1)
            selectDisk()
            next()
            fill("hostname", "-invalido")
            verify(!wizard.primaryButton.enabled)
            fill("hostname", "prata-qa")
            next()
            fill("confirmation", "0000")
            verify(!wizard.primaryButton.enabled)
            verify(findChild(wizard, "confirmation").validationMessage.length > 0)
            fill("confirmation", "64f2")
            verify(wizard.primaryButton.enabled)
            compare(findChild(wizard, "confirmation").validationMessage, "")
            mouseClick(wizard.backButton)
            next()
            compare(wizard.confirmation, "")
            verify(!wizard.primaryButton.enabled)
        }

        function test_keyboardDestination() {
            wizard.setPage(4)
            const first = findChild(wizard, "disk-0")
            verify(first)
            first.forceActiveFocus(Qt.TabFocusReason)
            keyClick(Qt.Key_Space)
            compare(wizard.diskIndex, 0)
            keyClick(Qt.Key_Down)
            verify(findChild(wizard, "disk-1").activeFocus)
            compare(wizard.diskIndex, 1)
            keyClick(Qt.Key_Down)
            compare(wizard.diskIndex, 1)
        }

        function test_inventoryStates() {
            wizard.simulation.scenario = Simulation.NoDisks
            wizard.setPage(4)
            compare(wizard.simulation.disks.length, 0)
            verify(!wizard.primaryButton.enabled)
            wizard.simulation.scenario = Simulation.Incompatible
            wizard.setPage(3)
            verify(!wizard.primaryButton.enabled)
            for (const scenario of [Simulation.Busy, Simulation.TooSmall]) {
                wizard.simulation.scenario = scenario
                wizard.setPage(4)
                verify(!findChild(wizard, "disk-1").enabled)
                verify(!findChild(wizard, "disk-2").enabled)
                mouseClick(findChild(wizard, "disk-1"))
                compare(wizard.diskIndex, -1)
                verify(!wizard.primaryButton.enabled)
            }
        }

        function test_engineInventoryAndReview() {
            engineInventory.publish("unavailable", ({}))
            wizard.inventory = engineInventory
            wizard.setPage(3)
            verify(!wizard.primaryButton.enabled)
            compare(wizard.disks.length, 0)
            engineInventory.publish("ready", { uefi: true, liveMediaVerified: true, disks: [
                { name: "Core", size: "4 GiB", kind: "usb", key: "usb-core", state: "media" },
                { name: "Disco do Engine", size: "32 GiB", kind: "generic", key: "wwn-clean", state: "ready" }
            ] })
            next()
            compare(wizard.page, 4)
            compare(wizard.disks.length, 2)
            verify(!findChild(wizard, "disk-0").enabled)
            mouseClick(findChild(wizard, "disk-1"))
            compare(wizard.disk.key, "wwn-clean")
            next()
            compare(wizard.page, 6)
            compare(engineInventory.requestedDevice, "wwn-clean")
            compare(engineInventory.reviewStatus, "loading")
            engineInventory.review = { deviceId: "wwn-clean", model: "Modelo no plano", size: "32 GiB",
                esp: "2 GiB", layout: ["gpt", "btrfs", "@root"], validForSeconds: 120,
                confirmation: "SIMULAR wwn-clean 34359738368" }
            engineInventory.reviewStatus = "ready"
            verify(findChild(wizard, "engineReviewDisk").text.includes("Modelo no plano"))
            verify(findChild(wizard, "engineReviewLayout").text.includes("@root"))
            verify(findChild(wizard, "engineReviewConfirmation").text.includes("SIMULAR wwn-clean 34359738368"))
            verify(!wizard.primaryButton.enabled)
            suite.width = 640
            suite.height = 360
            fill("engineConfirmation", "SIMULAR wwn-clean 34359738368 ")
            verify(!wizard.primaryButton.enabled)
            verify(findChild(wizard, "engineConfirmation").validationMessage.length > 0)
            keyClick(Qt.Key_Backspace)
            next()
            compare(engineInventory.submittedConfirmation, "SIMULAR wwn-clean 34359738368")
            compare(wizard.confirmation, "")
            compare(wizard.page, 6)
            verify(!wizard.backButton.enabled)
            verify(!wizard.primaryButton.enabled)
            engineInventory.reviewStatus = "simulated"
            mouseClick(wizard.backButton)
            compare(wizard.page, 4)
            compare(engineInventory.reviewStatus, "idle")
            next()
            compare(wizard.page, 6)
            engineInventory.publish("unavailable", ({}))
            compare(wizard.diskIndex, -1)
            compare(wizard.disks.length, 0)
            wizard.advance()
            verify(!wizard.simulation.timer.running)
        }

        function test_qaFlow_data() {
            return [{tag: "success", terminal: "succeeded", code: "-"},
                    {tag: "failed", terminal: "failed", code: "deploy_failed"},
                    {tag: "rejected", terminal: "rejected", code: ""},
                    {tag: "indeterminate", terminal: "indeterminate", code: "outcome_unconfirmed"},
                    {tag: "production-success", terminal: "succeeded", code: "-", production: true},
                    {tag: "production-rejected", terminal: "rejected", code: "", production: true},
                    {tag: "production-indeterminate", terminal: "indeterminate", code: "outcome_unconfirmed", production: true}]
        }
        function test_qaFlow(data) {
            engineInventory.publish("ready", {uefi: true, liveMediaVerified: true, disks: [
                {name: "QA virtual fixture", size: "68.72 GB", capacityBytes: 68719476736, kind: "nvme", key: "fixture", state: "ready"}
            ]})
            wizard.inventory = engineInventory
            wizard.installClient = qaClient
            wizard.productionInstall = data.production === true
            compare(wizard.realInstall, data.production === true)
            if (data.production) {
                wizard.setPage(1)
                wizard.selectKeyboard(2)
                verify(wizard.keyboardApplied)
                compare(wizard.keyboardId, "us-intl")
            }
            suite.width = 640
            suite.height = 360
            wizard.setPage(4)
            wizard.diskIndex = 0
            next()
            compare(wizard.page, 5)
            fill("hostname", "prata-qa")
            fill("installUser", "root")
            verify(!wizard.primaryButton.enabled)
            fill("installUser", "prataqa")
            if (data.production) {
                verify(!wizard.primaryButton.enabled)
                fill("fullName", "Prata QA")
                compare(wizard.fullName, "Prata QA")
            }
            next()
            compare(wizard.page, 6)
            if (data.production) {
                compare(qaClient.status, "idle") // No plan while reviewing.
                verify(!findChild(wizard, "qaConfirmation"))
                const consent = findChild(wizard, "productionConsent")
                verify(consent !== null)
                fill("qaUserPassword", "qa-user")
                fill("qaRootPassword", "qa-root")
                verify(!wizard.primaryButton.enabled)
                // Even an expired old plan does not discard form data.
                qaClient.publish("expired", [], "")
                compare(findChild(wizard, "qaUserPassword").text, "qa-user")
                consent.forceActiveFocus()
                keyClick(Qt.Key_Space)
                verify(consent.checked)
                verify(wizard.primaryButton.enabled)
                // Failed local submission clears credentials and consent.
                fill("qaRootPassword", "wrong")
                next()
                tryCompare(consent, "checked", false)
                compare(wizard.page, 6)
                compare(qaClient.starts, 0)
                compare(findChild(wizard, "qaUserPassword").text, "")
                compare(findChild(wizard, "qaRootPassword").text, "")
                fill("qaUserPassword", "qa-user")
                fill("qaRootPassword", "qa-root")
                consent.forceActiveFocus()
                keyClick(Qt.Key_Space)
                verify(wizard.primaryButton.enabled)
                next()
                tryCompare(wizard, "page", 7)
            } else {
                compare(qaClient.status, "ready")
                fill("qaConfirmation", "wrong")
                fill("qaUserPassword", "qa-user")
                fill("qaRootPassword", "qa-root")
                verify(!wizard.primaryButton.enabled)
                fill("qaConfirmation", qaClient.review.confirmation)
                verify(wizard.primaryButton.enabled)
                fill("qaRootPassword", "wrong")
                next()
                compare(wizard.page, 6)
                compare(qaClient.starts, 0)
                compare(findChild(wizard, "qaUserPassword").text, "")
                compare(findChild(wizard, "qaRootPassword").text, "")
                fill("qaUserPassword", "qa-user")
                fill("qaRootPassword", "qa-root")
                next()
            }
            compare(qaClient.starts, 1)
            compare(wizard.page, 7)
            verify(!wizard.backButton.enabled)
            verify(!wizard.primaryButton.enabled)
            wizard.advance()
            compare(qaClient.starts, 1)
            verify(!wizard.simulation.timer.running)
            const phases = ["validate", "verify_media", "storage", "deploy", "configure", "boot", "finalize"]
            if (data.terminal !== "rejected") {
                qaClient.publish("running", phases.slice(0, 2), "-")
                verify(findChild(wizard, "qaPhaseCount").text.includes("2"))
            }
            qaClient.publish(data.terminal, data.terminal === "succeeded" ? phases :
                             data.terminal === "rejected" ? [] : phases.slice(0, 4), data.code)
            tryCompare(wizard, "page", 8)
            compare(findChild(wizard, "qaResultCode").text, data.code || data.terminal)
            wizard.setPage(4)
            compare(wizard.page, 8)
            compare(qaClient.starts, 1)
        }

        function test_diskCardsAdapt() {
            wizard.setPage(4)
            const first = findChild(wizard, "disk-0")
            const second = findChild(wizard, "disk-1")
            tryVerify(() => first.x < second.x && first.y === second.y)
            first.forceActiveFocus(Qt.TabFocusReason)
            keyClick(Qt.Key_Right)
            compare(wizard.diskIndex, 1)
            suite.width = 640
            suite.height = 360
            tryVerify(() => first.x === second.x && first.y < second.y)
            second.forceActiveFocus(Qt.TabFocusReason)
            keyClick(Qt.Key_Up)
            compare(wizard.diskIndex, 0)
        }

        function test_outcomes_data() {
            return [{tag: "success", scenario: Simulation.Normal, result: "success"},
                    {tag: "failure", scenario: Simulation.Failure, result: "failed"},
                    {tag: "interrupted", scenario: Simulation.Interrupted, result: "interrupted"},
                    {tag: "disconnect", scenario: Simulation.Disconnected, result: "success"},
                    {tag: "indeterminate", scenario: Simulation.Indeterminate, result: "success"}]
        }
        function test_outcomes(data) {
            wizard.simulation.scenario = data.scenario
            if (data.scenario === Simulation.Disconnected)
                wizard.simulation.tickInterval = 120
            confirmPlan()
            next()
            compare(wizard.page, 7)
            if (data.scenario === Simulation.Disconnected) {
                tryCompare(wizard.simulation, "disconnected", true)
                compare(wizard.page, 7)
            }
            if (data.scenario === Simulation.Indeterminate)
                verify(wizard.simulation.indeterminate)
            tryCompare(wizard, "page", 8, 4500)
            compare(wizard.simulation.outcome, data.result)
        }

        function test_cancel() {
            wizard.simulation.tickInterval = 200
            confirmPlan()
            next()
            mouseClick(wizard.backButton)
            compare(wizard.simulation.outcome, "cancelled")
            compare(wizard.page, 8)
        }

        function test_setupAccount() {
            wizard.setup = true
            wizard.setPage(4)
            verify(!wizard.primaryButton.enabled)
            fill("fullName", "Pessoa Teste")
            fill("username", "root")
            fill("password", "amostra-42")
            fill("verification", "amostra-42")
            verify(!wizard.primaryButton.enabled)
            fill("username", "visitante")
            fill("verification", "outra-senha")
            verify(!wizard.primaryButton.enabled)
            verify(findChild(wizard, "verification").validationMessage.length > 0)
            fill("verification", "amostra-42")
            compare(findChild(wizard, "verification").validationMessage, "")
            next()
            compare(wizard.page, 5)
            mouseClick(wizard.backButton)
            compare(findChild(wizard, "password").text, "")
            verify(!wizard.primaryButton.enabled)
        }

        function test_compactAccountAccessibility_data() {
            return [
                {tag: "claro-pt-BR", english: false, theme: 1,
                    names: ["Nome completo", "Nome da conta", "Senha de teste", "Confirme a senha de teste"]},
                {tag: "escuro-en", english: true, theme: 2,
                    names: ["Full name", "Account name", "Test password", "Confirm test password"]}
            ]
        }

        function test_compactAccountAccessibility(data) {
            suite.width = 640
            suite.height = 360
            wizard.setup = true
            wizard.english = data.english
            wizard.themeMode = data.theme
            wizard.setPage(4)
            wait(50)
            const names = ["fullName", "username", "password", "verification"]
            const fields = names.map(name => findChild(wizard, name))
            const values = ["Pessoa Teste", "visitante", "amostra-42", "amostra-24"]

            function checkVisibleFocus(field) {
                tryVerify(() => {
                    const position = field.mapToItem(wizard.scroller, 0, 0)
                    return field.activeFocus && position.x >= 0 && position.y >= 0
                        && position.x + field.width <= wizard.scroller.availableWidth + 0.5
                        && position.y + field.height <= wizard.scroller.availableHeight + 0.5
                }, 2000, field.objectName + " should scroll fully into view")
            }

            // Tab enters the page from the preceding window control.
            findChild(wizard, "preferences").forceActiveFocus(Qt.TabFocusReason)
            for (let i = 0; i < fields.length; ++i) {
                keyClick(Qt.Key_Tab)
                const field = fields[i]
                checkVisibleFocus(field)
                const info = goldenCheck.accessibleField(field)
                compare(info.name, data.names[i], field.objectName + " " + JSON.stringify(info)
                        + " QML: " + field.Accessible.name)
                verify(info.editable && info.focusable, field.objectName)
                compare(info.password, i >= 2)
                for (const character of values[i])
                    keyClick(character)
            }

            verify(!wizard.primaryButton.enabled)
            const error = goldenCheck.accessibleField(fields[3]).description
            compare(error, data.english ? "The passwords must match." : "As senhas precisam coincidir.")
            fill("verification", "amostra-42")
            compare(goldenCheck.accessibleField(fields[3]).description, "")
            verify(wizard.primaryButton.enabled)
            for (let i = fields.length - 2; i >= 0; --i) {
                keyClick(Qt.Key_Tab, Qt.ShiftModifier)
                checkVisibleFocus(fields[i])
            }
        }

        function test_previewOptions() {
            mouseClick(findChild(wizard, "preferences"))
            const dialog = findChild(wizard, "previewOptions")
            tryVerify(() => dialog.opened)
            const selector = findChild(dialog, "previewTheme")
            selector.forceActiveFocus()
            keyClick(Qt.Key_Down)
            compare(wizard.themeMode, 2)
            keyClick(Qt.Key_Escape)
            tryVerify(() => !dialog.opened)
        }

        function test_pageTransition() {
            wizard.lessMotion = false
            mouseClick(wizard.primaryButton)
            compare(wizard.page, 1)
            verify(wizard.pageOpacity < 1)
            tryCompare(wizard, "pageOpacity", 1)
            mouseClick(wizard.backButton)
            compare(wizard.page, 0)
            wizard.lessMotion = true
            compare(wizard.pageOpacity, 1)
            next()
            compare(wizard.pageOpacity, 1)
        }

        function test_compactAndBilingual() {
            for (const size of [[960, 640], [640, 360], [360, 300]]) {
                suite.width = size[0]
                suite.height = size[1]
                for (const english of [false, true]) {
                    wizard.english = english
                    wizard.themeMode = english ? 2 : 1
                    for (const setup of [false, true]) {
                        wizard.setup = setup
                        for (let page = 0; page <= wizard.lastPage; ++page) {
                            wizard.setPage(page)
                            wait(20)
                            for (const button of [wizard.backButton, wizard.primaryButton]) {
                                const position = button.mapToItem(wizard, 0, 0)
                                verify(!button.visible || (position.x >= 0 && position.y >= 0
                                       && position.x + button.width <= wizard.width + 0.5
                                       && position.y + button.height <= wizard.height + 0.5),
                                       "footer at " + size + " page " + page + " " + button.text
                                       + " at " + position + ", height " + button.height)
                            }
                            compare(wizard.scroller.contentWidth, wizard.scroller.availableWidth)
                        }
                        wizard.setPage(0)
                    }
                }
            }
        }

        function capture(name) {
            mouseMove(wizard, 4, 4)
            waitForRendering(wizard)
            wait(30)
            grabImage(wizard).save(captureDirectory + "/" + name + ".png")
            if (goldenDirectory) {
                const mismatch = goldenCheck.compareCapture(name, goldenDirectory, captureDirectory)
                verify(mismatch.length === 0, mismatch)
            }
        }

        function test_capture() {
            verify(!goldenDirectory || captureDirectory,
                   "Set PRATA_CAPTURE_DIR to an output directory separate from PRATA_GOLDEN_DIR.")
            verify(!goldenDirectory || goldenDirectory !== captureDirectory,
                   "A regression test must not overwrite its references.")
            if (!captureDirectory)
                skip("Set PRATA_CAPTURE_DIR to save the screen catalog.")
            const installNames = ["01-boas-vindas", "02-idioma", "03-avisos", "04-compatibilidade",
                                  "05-destino", "06-opcoes", "07-revisao", "08-instalacao", "09-conclusao"]
            const setupNames = ["01-boas-vindas", "02-regiao", "03-acessibilidade", "04-rede", "05-conta", "06-finalizacao"]
            for (const theme of [1, 2]) {
                wizard.themeMode = theme
                const prefix = theme === 1 ? "claro-" : "escuro-"
                wizard.setup = false
                wizard.diskIndex = 0
                wizard.simulation.outcome = "success"
                wizard.simulation.tick = 7
                for (let page = 0; page < installNames.length; ++page) {
                    wizard.setPage(page)
                    capture(prefix + "installer-" + installNames[page])
                }
                wizard.setPage(6)
                fill("confirmation", "0000")
                findChild(wizard, "confirmation").cursorVisible = false
                capture(prefix + "estado-confirmacao-invalida")
                wizard.setPage(8)
                wizard.simulation.outcome = "failed"
                wizard.details = true
                capture(prefix + "estado-falha")
                wizard.details = false
                wizard.simulation.outcome = "interrupted"
                capture(prefix + "estado-interrompido")
                wizard.simulation.outcome = "cancelled"
                capture(prefix + "estado-cancelado")
                for (const [scenario, page, name] of [
                    [Simulation.NoDisks, 4, "sem-discos"], [Simulation.Incompatible, 3, "incompativel"],
                    [Simulation.Busy, 4, "disco-ocupado"], [Simulation.TooSmall, 4, "espaco-insuficiente"],
                    [Simulation.Disconnected, 7, "reconectando"], [Simulation.Indeterminate, 7, "indeterminado"]]) {
                    wizard.simulation.scenario = scenario
                    wizard.diskIndex = page === 7 ? 0 : -1
                    wizard.simulation.tick = 4
                    wizard.setPage(page)
                    capture(prefix + "estado-" + name)
                }
                wizard.simulation.scenario = Simulation.Normal
                wizard.setup = true
                for (let page = 0; page < setupNames.length; ++page) {
                    wizard.setPage(page)
                    capture(prefix + "setup-" + setupNames[page])
                }
                wizard.setPage(4)
                fill("fullName", "Pessoa Teste")
                fill("username", "visitante")
                fill("password", "amostra-42")
                fill("verification", "amostra-24")
                findChild(wizard, "verification").cursorVisible = false
                capture(prefix + "estado-senhas-divergentes")
                wizard.setPage(0)
                suite.width = 640
                suite.height = 360
                wizard.setPage(4)
                capture(prefix + "compacto-conta")
                suite.width = 960
                suite.height = 640
                wizard.setPage(0)
                wizard.setup = false
                suite.width = 640
                suite.height = 360
                wizard.setPage(4)
                capture(prefix + "compacto-destino")
                suite.width = 960
                suite.height = 640
                wizard.setPage(0)
            }
        }
    }
}
