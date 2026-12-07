qt_add_executable(prata-installer main.cpp inventoryclient.cpp inventoryclient.h
    operationmonitor.cpp operationmonitor.h
    installclient.cpp installclient.h credentialmemfd.cpp credentialmemfd.h)
qt_add_qml_module(prata-installer
    URI Prata.Installer
    NO_IMPORT_SCAN
    QML_FILES Main.qml Wizard.qml Theme.qml NavButton.qml PageHeading.qml
        InstallPages.qml SetupPages.qml Simulation.qml Glyph.qml FormField.qml
    RESOURCES mark.svg
        icons/drive-illustration.svg
        icons/nvme-illustration.svg
        icons/ssd-illustration.svg
        icons/usb-illustration.svg
        icons/review-illustration.svg
        icons/success-illustration.svg
        icons/account-illustration.svg
        icons/drive-harddisk.svg
        icons/drive-removable-media.svg
        icons/preferences-desktop-locale.svg
        icons/text-x-generic.svg
        icons/computer.svg
        icons/preferences-system.svg
        icons/view-list-details.svg
        icons/dialog-ok.svg
        icons/dialog-warning.svg
        icons/preferences-desktop-accessibility.svg
        icons/network-wireless.svg
        icons/user-identity.svg
)
target_link_libraries(prata-installer PRIVATE Qt6::Quick Qt6::QuickControls2 Qt6::DBus)
