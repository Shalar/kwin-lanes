import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.kcmutils as KCM

KCM.SimpleKCM {
    property string cfg_regionMode
    property alias cfg_manualSplits: splits.text
    property alias cfg_launchIntoLane: launchIntoLane.checked

    Kirigami.FormLayout {
        QQC2.RadioButton {
            Kirigami.FormData.label: i18n("Lanes:")
            text: i18n("From KWin-Lanes (follows tiling layout)")
            checked: cfg_regionMode === "auto"
            onToggled: if (checked) cfg_regionMode = "auto"
        }
        QQC2.RadioButton {
            text: i18n("Manual")
            checked: cfg_regionMode === "manual"
            onToggled: if (checked) cfg_regionMode = "manual"
        }
        QQC2.RadioButton {
            text: i18n("No splitting")
            checked: cfg_regionMode === "screen"
            onToggled: if (checked) cfg_regionMode = "screen"
        }
        QQC2.TextField {
            id: splits
            Kirigami.FormData.label: i18n("Manual split proportions:")
            enabled: cfg_regionMode === "manual"
            placeholderText: "25,50,25"
        }

        Item { Kirigami.FormData.isSection: true }

        QQC2.CheckBox {
            id: launchIntoLane
            Kirigami.FormData.label: i18n("Launching:")
            text: i18n("Open apps started from a lane in that lane")
        }

        QQC2.Label {
            Layout.maximumWidth: Kirigami.Units.gridUnit * 24
            wrapMode: Text.Wrap
            font: Kirigami.Theme.smallFont
            text: i18n("Each lane is a full task manager: grouping, previews and the other options on the Appearance and Behavior pages apply to every lane. Apps you pin stay in the lane you pinned them in.")
        }
    }
}
