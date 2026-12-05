import QtQuick
import org.kde.kirigami as Kirigami

Kirigami.Icon {
    id: glyph
    property string name
    source: name.length > 0 ? Qt.resolvedUrl("icons/" + name + ".svg") : ""
    Accessible.ignored: true
}
