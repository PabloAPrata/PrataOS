import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

Loader {
    id: pages
    required property var host
    readonly property Theme tokens: host.tokens
    sourceComponent: [welcome, regional, accessibility, network, account, appearance][host.page]

    function t(pt: string, en: string): string { return host.t(pt, en) }

    Component {
        id: welcome
        PageHeading {
            tokens: pages.tokens
            brand: true
            centered: true
            large: !pages.host.compact
            title: pages.t("Seu primeiro acesso", "Your first sign-in")
            subtitle: pages.t("Escolha suas preferências e veja como criar uma conta local no PrataOS.",
                              "Choose your preferences and see how to create a local PrataOS account.")
        }
    }
    Component {
        id: regional
        ColumnLayout {
            spacing: 10
            PageHeading {
                Layout.fillWidth: true
                tokens: pages.tokens
                iconName: "preferences-desktop-locale"
                title: pages.t("Preferências regionais", "Regional preferences")
                subtitle: pages.t("Revise as preferências antes do primeiro acesso.", "Review your preferences before signing in.")
            }
            Label { text: pages.t("Idioma", "Language") }
            ComboBox {
                Layout.fillWidth: true
                Accessible.name: pages.t("Idioma", "Language")
                model: ["Português (Brasil)", "English"]
                currentIndex: pages.host.english ? 1 : 0
                onActivated: index => pages.host.english = index === 1
            }
            Label { text: pages.t("Teclado", "Keyboard") }
            ComboBox {
                Layout.fillWidth: true
                Accessible.name: pages.t("Teclado", "Keyboard")
                model: ["Português (ABNT2)", pages.t("Inglês (EUA)", "English (US)")]
                currentIndex: pages.host.keyboard
                onActivated: index => pages.host.keyboard = index
            }
            Label { text: pages.t("Fuso horário", "Time zone") }
            ComboBox {
                Layout.fillWidth: true
                Accessible.name: pages.t("Fuso horário", "Time zone")
                model: ["America/Sao_Paulo", "UTC"]
                currentIndex: pages.host.timeZone
                onActivated: index => pages.host.timeZone = index
            }
        }
    }
    Component {
        id: accessibility
        ColumnLayout {
            spacing: 12
            PageHeading {
                Layout.fillWidth: true
                tokens: pages.tokens
                iconName: "preferences-desktop-accessibility"
                title: pages.t("Acessibilidade", "Accessibility")
                subtitle: pages.t("Ajuste a apresentação do assistente.", "Adjust the setup wizard presentation.")
            }
            CheckBox {
                text: pages.t("Reduzir movimento", "Reduce motion")
                checked: pages.host.lessMotion
                onToggled: pages.host.lessMotion = checked
            }
            Label {
                Layout.fillWidth: true
                wrapMode: Text.WordWrap
                color: pages.tokens.muted
                text: pages.t("Use Tab e Shift+Tab para percorrer os controles. Pressione Espaço para ativar o controle em foco.",
                              "Use Tab and Shift+Tab to move between controls. Press Space to activate the focused control.")
            }
        }
    }
    Component {
        id: network
        ColumnLayout {
            spacing: 14
            PageHeading {
                Layout.fillWidth: true
                tokens: pages.tokens
                iconName: "network-wireless"
                title: pages.t("Conexão de rede", "Network connection")
                subtitle: pages.t("A configuração pode ser concluída offline.", "You can complete setup offline.")
            }
            CheckBox {
                text: pages.t("Usar a rede de teste Prata Lab", "Use the Prata Lab test network")
                checked: pages.host.connectionSelected
                onToggled: pages.host.connectionSelected = checked
            }
            Label {
                Layout.fillWidth: true
                text: pages.t("Uma rede real poderá ser configurada depois, pelo Plasma.",
                              "You can configure an actual network later from Plasma.")
                color: pages.tokens.muted
                wrapMode: Text.WordWrap
            }
        }
    }
    Component {
        id: account
        ColumnLayout {
            id: form
            readonly property bool usernameValid: /^[a-z_][a-z0-9_-]{0,30}$/.test(username.text) && username.text !== "root"
            readonly property bool passwordValid: password.text.length >= 8
            readonly property bool valid: fullName.text.trim().length > 0 && usernameValid
                                          && passwordValid && password.text === verification.text
            onValidChanged: pages.host.credentialsValid = valid
            Component.onCompleted: pages.host.credentialsValid = valid
            Component.onDestruction: pages.host.credentialsValid = false
            spacing: 8
            PageHeading {
                Layout.fillWidth: true
                Layout.bottomMargin: 10
                tokens: pages.tokens
                centered: true
                artwork: "icons/account-illustration.svg"
                artworkSize: pages.host.compact ? 70 : 110
                title: pages.t("Crie sua conta", "Create your account")
                subtitle: pages.t("Use dados fictícios nesta prévia.", "Use fictional details in this preview.")
            }
            Label { text: pages.t("Nome completo", "Full name") }
            FormField {
                tokens: pages.tokens
                Layout.fillWidth: true
                id: fullName
                objectName: "fullName"
                Accessible.name: pages.t("Nome completo", "Full name")
                maximumLength: 100
            }
            Label { text: pages.t("Nome da conta", "Account name") }
            FormField {
                tokens: pages.tokens
                Layout.fillWidth: true
                id: username
                objectName: "username"
                Accessible.name: pages.t("Nome da conta", "Account name")
                maximumLength: 31
                validationMessage: text.length > 0 && !form.usernameValid
                    ? pages.t("Use um nome em minúsculas, como visitante.", "Use a lowercase name, such as visitor.") : ""
            }
            GridLayout {
                Layout.fillWidth: true
                columns: width > 420 ? 2 : 1
                columnSpacing: 12
                rowSpacing: 9
                ColumnLayout {
                    Layout.fillWidth: true
                    Layout.preferredWidth: 1
                    Label { text: pages.t("Senha de teste", "Test password") }
                    FormField {
                        tokens: pages.tokens
                        Layout.fillWidth: true
                        id: password
                        objectName: "password"
                        echoMode: TextInput.Password
                        inputMethodHints: Qt.ImhSensitiveData | Qt.ImhNoPredictiveText
                        Accessible.name: pages.t("Senha de teste", "Test password")
                        validationMessage: text.length > 0 && !activeFocus && !form.passwordValid
                            ? pages.t("Use pelo menos oito caracteres.", "Use at least eight characters.") : ""
                    }
                }
                ColumnLayout {
                    Layout.fillWidth: true
                    Layout.preferredWidth: 1
                    Label { text: pages.t("Confirme a senha", "Confirm password") }
                    FormField {
                        tokens: pages.tokens
                        Layout.fillWidth: true
                        id: verification
                        objectName: "verification"
                        echoMode: TextInput.Password
                        inputMethodHints: Qt.ImhSensitiveData | Qt.ImhNoPredictiveText
                        Accessible.name: pages.t("Confirme a senha de teste", "Confirm test password")
                        validationMessage: text.length > 0 && text !== password.text
                            ? pages.t("As senhas precisam coincidir.", "The passwords must match.") : ""
                    }
                }
            }
            Label {
                Layout.fillWidth: true
                wrapMode: Text.WordWrap
                readonly property string problem: username.validationMessage || password.validationMessage || verification.validationMessage
                color: problem ? pages.tokens.error : pages.tokens.muted
                text: problem || pages.t("Use um nome de conta em minúsculas e pelo menos oito caracteres na senha.",
                                         "Use a lowercase account name and at least eight characters for the password.")
            }
        }
    }
    Component {
        id: appearance
        ColumnLayout {
            spacing: 14
            PageHeading {
                Layout.fillWidth: true
                tokens: pages.tokens
                iconName: "dialog-ok"
                title: pages.t("Tudo pronto para o primeiro acesso", "Ready for your first sign-in")
                subtitle: pages.t("Escolha a aparência que prefere para o PrataOS.", "Choose how you want PrataOS to look.")
            }
            Label { text: pages.t("Aparência", "Appearance") }
            ComboBox {
                Layout.fillWidth: true
                Accessible.name: pages.t("Aparência", "Appearance")
                model: [pages.t("Sistema", "System"), pages.t("Claro", "Light"), pages.t("Escuro", "Dark")]
                currentIndex: pages.host.themeMode
                onActivated: index => pages.host.themeMode = index
            }
            Label {
                Layout.fillWidth: true
                text: pages.t("A conta de teste existe apenas nesta prévia.", "The test account exists only in this preview.")
                wrapMode: Text.WordWrap
                color: pages.tokens.muted
            }
        }
    }
}
