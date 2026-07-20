pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import Quickshell.Io
import qs.Common
import qs.Services
import qs.Widgets
import qs.Modules.Plugins

PluginComponent {
    id: root

    layerNamespacePlugin: "cpu-thermal-indicator"

    property int updateInterval: pluginData.updateInterval || 2
    property string sensorProvider: pluginData.sensorProvider || "thinkpad"
    property string cpuTemperatureSource: pluginData.cpuTemperatureSource || "coretemp"
    property string displayMode: pluginData.displayMode || "separate"
    property string temperatureUnit: pluginData.temperatureUnit || "celsius"

    property bool sensorFound: false
    property real cpuTempC: -1
    property int fanRpm: -1
    property int fanCount: 0
    property string sensorPath: ""
    property string sensorName: ""
    property string cpuSensorPath: ""
    property string cpuSensorName: ""
    property string tempLabel: ""
    property string fanLabel: ""
    property string errorText: ""
    property string lastUpdated: ""

    property bool _pendingFound: false
    property real _pendingTempC: -1
    property int _pendingFanRpm: -1
    property int _pendingFanCount: 0
    property string _pendingSensorPath: ""
    property string _pendingSensorName: ""
    property string _pendingCpuSensorPath: ""
    property string _pendingCpuSensorName: ""
    property string _pendingTempLabel: ""
    property string _pendingFanLabel: ""
    property string _pendingError: ""
    property var _pendingTemperatures: []
    property var _pendingFans: []

    ListModel {
        id: temperaturesModel
    }

    ListModel {
        id: fansModel
    }

    function formatTemp(value) {
        if (value < 0)
            return root.temperatureUnit === "fahrenheit" ? "-- °F" : "-- °C";

        if (root.temperatureUnit === "fahrenheit")
            return (value * 9 / 5 + 32).toFixed(0) + " °F";

        return value.toFixed(0) + " °C";
    }

    function formatFan(value) {
        return value >= 0 ? value.toFixed(0) + " rpm" : "-- rpm";
    }

    function tempColor(value) {
        if (value < 0)
            return Theme.surfaceVariantText;
        if (value >= 85)
            return Theme.error;
        if (value >= 70)
            return Theme.info;
        return Theme.primary;
    }

    function tempIconColor(value) {
        if (value > 85)
            return Theme.tempDanger;
        if (value > 69)
            return Theme.tempWarning;
        return Theme.widgetIconColor;
    }

    function startPoll() {
        if (!sensorProcess.running) {
            root._pendingFound = false;
            root._pendingTempC = -1;
            root._pendingFanRpm = -1;
            root._pendingFanCount = 0;
            root._pendingSensorPath = "";
            root._pendingSensorName = "";
            root._pendingCpuSensorPath = "";
            root._pendingCpuSensorName = "";
            root._pendingTempLabel = "";
            root._pendingFanLabel = "";
            root._pendingError = "";
            root._pendingTemperatures = [];
            root._pendingFans = [];
            sensorProcess.running = true;
        }
    }

    pillClickAction: function () {
        let popout = null;
        for (let i = 0; i < root.data.length; i++) {
            if (root.data[i] && typeof root.data[i].toggle === "function" && root.data[i].triggerY !== undefined) {
                popout = root.data[i];
                break;
            }
        }
        if (popout) {
            if (root.isVertical) {
                popout.triggerY += root.height / 2;
            }
            popout.toggle();
        }
    }

    Timer {
        id: pollTimer
        interval: root.updateInterval * 1000
        running: true
        repeat: true
        onTriggered: root.startPoll()
    }

    Process {
        id: sensorProcess
        command: [
            "sh", "-c",
            "provider=\"$1\"; cpu_source=\"$2\"; selected=\"\"; selected_name=\"\"; cpu_selected=\"\"; cpu_selected_name=\"\"; " +
            "is_num() { case \"$1\" in ''|*[!0-9-]*) return 1 ;; *) return 0 ;; esac; }; " +
            "valid_temp() { v=$(cat \"$1\" 2>/dev/null); is_num \"$v\" && [ \"$v\" -gt 0 ]; }; " +
            "valid_fan() { v=$(cat \"$1\" 2>/dev/null); is_num \"$v\" && [ \"$v\" -ge 0 ]; }; " +
            "emit_all_temps() { for d in /sys/class/hwmon/hwmon*; do [ -d \"$d\" ] || continue; dn=$(cat \"$d/name\" 2>/dev/null); [ -n \"$dn\" ] || dn=$(basename \"$d\"); for input in \"$d\"/temp*_input; do [ -e \"$input\" ] || continue; if valid_temp \"$input\"; then tv=$(cat \"$input\" 2>/dev/null); lf=${input%_input}_label; tl=$(cat \"$lf\" 2>/dev/null); [ -n \"$tl\" ] || tl=$(basename \"$input\"); printf 'ALLTEMP\\t%s\\t%s\\t%s\\t%s\\t%s\\n' \"$dn\" \"$tl\" \"$tv\" \"$d\" \"$(basename \"$input\")\"; fi; done; done; }; " +
            "pick_name() { wanted=\"$1\"; for d in /sys/class/hwmon/hwmon*; do [ -d \"$d\" ] || continue; n=$(cat \"$d/name\" 2>/dev/null); case \"$n:$d\" in *$wanted*) selected=\"$d\"; selected_name=\"$n\"; return 0 ;; esac; done; return 1; }; " +
            "pick_cpu_coretemp() { for d in /sys/class/hwmon/hwmon*; do [ -d \"$d\" ] || continue; n=$(cat \"$d/name\" 2>/dev/null); case \"$n\" in *coretemp*) cpu_selected=\"$d\"; cpu_selected_name=\"$n\"; return 0 ;; esac; done; return 1; }; " +
            "pick_cpu_hwmon4() { [ -d /sys/class/hwmon/hwmon4 ] || return 1; cpu_selected=/sys/class/hwmon/hwmon4; cpu_selected_name=$(cat /sys/class/hwmon/hwmon4/name 2>/dev/null); return 0; }; " +
            "pick_cpu_fan_sensor() { [ -n \"$selected\" ] || return 1; cpu_selected=\"$selected\"; cpu_selected_name=\"$selected_name\"; return 0; }; " +
            "pick_cpu_auto() { pick_cpu_coretemp || pick_cpu_fan_sensor || pick_cpu_hwmon4; }; " +
            "pick_with_fan_temp() { for d in /sys/class/hwmon/hwmon*; do [ -d \"$d\" ] || continue; has_temp=0; has_fan=0; for f in \"$d\"/temp*_input; do [ -e \"$f\" ] && valid_temp \"$f\" && has_temp=1; done; for f in \"$d\"/fan*_input; do [ -e \"$f\" ] && valid_fan \"$f\" && has_fan=1; done; if [ \"$has_temp\" = 1 ] && [ \"$has_fan\" = 1 ]; then selected=\"$d\"; selected_name=$(cat \"$d/name\" 2>/dev/null); return 0; fi; done; return 1; }; " +
            "pick_any_temp() { for d in /sys/class/hwmon/hwmon*; do [ -d \"$d\" ] || continue; for f in \"$d\"/temp*_input; do [ -e \"$f\" ] && valid_temp \"$f\" && selected=\"$d\" && selected_name=$(cat \"$d/name\" 2>/dev/null) && return 0; done; done; return 1; }; " +
            "case \"$provider\" in hwmon4) [ -d /sys/class/hwmon/hwmon4 ] && selected=/sys/class/hwmon/hwmon4 && selected_name=$(cat /sys/class/hwmon/hwmon4/name 2>/dev/null) ;; coretemp) pick_name coretemp ;; thinkpad) pick_name thinkpad ;; *) pick_name thinkpad || pick_with_fan_temp || pick_name coretemp || pick_any_temp ;; esac; " +
            "case \"$cpu_source\" in coretemp) pick_cpu_coretemp || pick_cpu_fan_sensor || pick_cpu_hwmon4 ;; fanSensor) pick_cpu_fan_sensor || pick_cpu_coretemp || pick_cpu_hwmon4 ;; hwmon4) pick_cpu_hwmon4 || pick_cpu_coretemp || pick_cpu_fan_sensor ;; *) pick_cpu_auto ;; esac; " +
            "[ -n \"$cpu_selected\" ] || { cpu_selected=\"$selected\"; cpu_selected_name=\"$selected_name\"; }; " +
            "emit_all_temps; " +
            "if [ -z \"$selected\" ]; then echo 'ERROR:No readable hwmon sensor found'; exit 0; fi; " +
            "printf 'HWMON\\t%s\\t%s\\n' \"$selected\" \"$selected_name\"; " +
            "printf 'CPUHWMON\\t%s\\t%s\\n' \"$cpu_selected\" \"$cpu_selected_name\"; " +
            "temp_file=\"\"; temp_label=\"\"; " +
            "for lf in \"$cpu_selected\"/temp*_label; do [ -e \"$lf\" ] || continue; label=$(cat \"$lf\" 2>/dev/null); input=${lf%_label}_input; case \"$label\" in 'Package id 0'|*CPU*|*cpu*) if valid_temp \"$input\"; then temp_file=\"$input\"; temp_label=\"$label\"; break; fi ;; esac; done; " +
            "if [ -z \"$temp_file\" ]; then for input in \"$cpu_selected\"/temp*_input; do [ -e \"$input\" ] || continue; if valid_temp \"$input\"; then temp_file=\"$input\"; label_file=${input%_input}_label; temp_label=$(cat \"$label_file\" 2>/dev/null); [ -n \"$temp_label\" ] || temp_label=$(basename \"$input\"); break; fi; done; fi; " +
            "if [ -n \"$temp_file\" ]; then temp_value=$(cat \"$temp_file\" 2>/dev/null); printf 'TEMP\\t%s\\t%s\\t%s\\n' \"$temp_label\" \"$temp_value\" \"$(basename \"$temp_file\")\"; fi; " +
            "for input in \"$selected\"/fan*_input; do [ -e \"$input\" ] || continue; if valid_fan \"$input\"; then fan_value=$(cat \"$input\" 2>/dev/null); label_file=${input%_input}_label; fan_label=$(cat \"$label_file\" 2>/dev/null); [ -n \"$fan_label\" ] || fan_label=$(basename \"$input\"); printf 'FAN\\t%s\\t%s\\t%s\\n' \"$fan_label\" \"$fan_value\" \"$(basename \"$input\")\"; fi; done",
            "sensor-read", root.sensorProvider, root.cpuTemperatureSource
        ]

        stdout: SplitParser {
            onRead: line => {
                if (line.startsWith("HWMON\t")) {
                    var hparts = line.split("\t");
                    root._pendingSensorPath = hparts[1] || "";
                    root._pendingSensorName = (hparts[2] || "").trim();
                    return;
                }

                if (line.startsWith("CPUHWMON\t")) {
                    var cparts = line.split("\t");
                    root._pendingCpuSensorPath = cparts[1] || "";
                    root._pendingCpuSensorName = (cparts[2] || "").trim();
                    return;
                }

                if (line.startsWith("TEMP\t")) {
                    var tparts = line.split("\t");
                    var rawTemp = parseFloat(tparts[2]);
                    if (!isNaN(rawTemp)) {
                        root._pendingTempC = rawTemp / 1000;
                        root._pendingTempLabel = (tparts[1] || tparts[3] || "CPU").trim();
                        root._pendingFound = true;
                    }
                    return;
                }

                if (line.startsWith("FAN\t")) {
                    var fparts = line.split("\t");
                    var rawFan = parseInt(fparts[2]);
                    if (!isNaN(rawFan)) {
                        root._pendingFanCount += 1;
                        var label = (fparts[1] || fparts[3] || ("fan" + root._pendingFanCount)).trim();
                        root._pendingFans.push({
                            label: label,
                            rpm: rawFan
                        });
                        if (rawFan > root._pendingFanRpm) {
                            root._pendingFanRpm = rawFan;
                            root._pendingFanLabel = label;
                        }
                        root._pendingFound = true;
                    }
                    return;
                }

                if (line.startsWith("ALLTEMP\t")) {
                    var aparts = line.split("\t");
                    var allRawTemp = parseFloat(aparts[3]);
                    if (!isNaN(allRawTemp)) {
                        root._pendingTemperatures.push({
                            device: (aparts[1] || "hwmon").trim(),
                            label: (aparts[2] || aparts[5] || "temp").trim(),
                            tempC: allRawTemp / 1000,
                            path: (aparts[4] || "").trim()
                        });
                    }
                    return;
                }

                if (line.startsWith("ERROR:")) {
                    root._pendingError = line.slice(6).trim();
                }
            }
        }

        onExited: exitCode => {
            root.sensorFound = root._pendingFound;
            root.cpuTempC = root._pendingTempC;
            root.fanRpm = root._pendingFanRpm;
            root.fanCount = root._pendingFanCount;
            root.sensorPath = root._pendingSensorPath;
            root.sensorName = root._pendingSensorName;
            root.cpuSensorPath = root._pendingCpuSensorPath;
            root.cpuSensorName = root._pendingCpuSensorName;
            root.tempLabel = root._pendingTempLabel;
            root.fanLabel = root._pendingFanLabel;
            root.errorText = root._pendingError;
            root.lastUpdated = Qt.formatTime(new Date(), "HH:mm:ss");

            temperaturesModel.clear();
            for (var i = 0; i < root._pendingTemperatures.length; i++) {
                temperaturesModel.append(root._pendingTemperatures[i]);
            }

            fansModel.clear();
            for (var j = 0; j < root._pendingFans.length; j++) {
                fansModel.append(root._pendingFans[j]);
            }
        }
    }

    Component.onCompleted: root.startPoll()

    horizontalBarPill: Component {
        Row {
            spacing: Theme.spacingS
            visible: true

            Row {
                visible: root.displayMode !== "fan"
                spacing: 2
                anchors.verticalCenter: parent.verticalCenter

                DankIcon {
                    name: "device_thermostat"
                    size: Theme.barIconSize(root.barThickness, undefined, root.barConfig?.maximizeWidgetIcons, root.barConfig?.iconScale)
                    color: root.tempIconColor(root.cpuTempC)
                    anchors.verticalCenter: parent.verticalCenter
                }

                StyledText {
                    text: root.formatTemp(root.cpuTempC)
                    font.pixelSize: Theme.barTextSize(root.barThickness, root.barConfig?.fontScale, root.barConfig?.maximizeWidgetText)
                    color: Theme.surfaceText
                    anchors.verticalCenter: parent.verticalCenter
                }
            }

            Row {
                visible: root.displayMode !== "temperature"
                spacing: 2
                anchors.verticalCenter: parent.verticalCenter

                DankIcon {
                    name: "toys_fan"
                    size: root.iconSize
                    color: root.fanRpm >= 0 ? Theme.info : Theme.surfaceVariantText
                    anchors.verticalCenter: parent.verticalCenter
                }

                StyledText {
                    text: root.formatFan(root.fanRpm)
                    font.pixelSize: Theme.barTextSize(root.barThickness, root.barConfig?.fontScale, root.barConfig?.maximizeWidgetText)
                    color: Theme.surfaceText
                    anchors.verticalCenter: parent.verticalCenter
                }
            }
        }
    }

    verticalBarPill: Component {
        Column {
            spacing: Theme.spacingXS
            visible: true

            Column {
                visible: root.displayMode !== "fan"
                spacing: 1
                anchors.horizontalCenter: parent.horizontalCenter

                DankIcon {
                    name: "device_thermostat"
                    size: Theme.barIconSize(root.barThickness, undefined, root.barConfig?.maximizeWidgetIcons, root.barConfig?.iconScale)
                    color: root.tempIconColor(root.cpuTempC)
                    anchors.horizontalCenter: parent.horizontalCenter
                }

                StyledText {
                    text: root.formatTemp(root.cpuTempC).replace(" ", "\n")
                    horizontalAlignment: Text.AlignHCenter
                    font.pixelSize: Theme.barTextSize(root.barThickness, root.barConfig?.fontScale, root.barConfig?.maximizeWidgetText)
                    color: Theme.surfaceText
                }
            }

            Column {
                visible: root.displayMode !== "temperature"
                spacing: 1
                anchors.horizontalCenter: parent.horizontalCenter

                DankIcon {
                    name: "toys_fan"
                    size: root.iconSize
                    color: root.fanRpm >= 0 ? Theme.info : Theme.surfaceVariantText
                    anchors.horizontalCenter: parent.horizontalCenter
                }

                StyledText {
                    text: root.fanRpm >= 0 ? root.fanRpm.toFixed(0) : "--"
                    horizontalAlignment: Text.AlignHCenter
                    font.pixelSize: Theme.barTextSize(root.barThickness, root.barConfig?.fontScale, root.barConfig?.maximizeWidgetText)
                    color: Theme.surfaceText
                }
            }
        }
    }

    popoutContent: Component {
        PopoutComponent {
            showCloseButton: false

            Column {
                width: parent.width
                spacing: Theme.spacingM

                StyledText {
                    width: parent.width
                    text: "CPU Thermal Monitor"
                    font.pixelSize: Theme.fontSizeLarge
                    font.weight: Font.Bold
                    color: Theme.surfaceText
                    horizontalAlignment: Text.AlignHCenter
                }

                StyledRect {
                    visible: !root.sensorFound
                    width: parent.width
                    height: 68
                    radius: Theme.cornerRadius
                    color: Qt.rgba(Theme.error.r, Theme.error.g, Theme.error.b, 0.08)

                    Row {
                        anchors.fill: parent
                        anchors.margins: Theme.spacingM
                        spacing: Theme.spacingS

                        DankIcon {
                            name: "error"
                            size: 24
                            color: Theme.error
                            anchors.verticalCenter: parent.verticalCenter
                        }

                        StyledText {
                            width: parent.width - 24 - Theme.spacingS
                            text: root.errorText || "No readable temperature or fan sensor found"
                            font.pixelSize: Theme.fontSizeSmall
                            color: Theme.surfaceText
                            wrapMode: Text.WordWrap
                            anchors.verticalCenter: parent.verticalCenter
                        }
                    }
                }

                Row {
                    width: parent.width
                    spacing: Theme.spacingS

                    StyledRect {
                        width: (parent.width - Theme.spacingS) / 2
                        height: 84
                        radius: Theme.cornerRadius
                        color: Qt.rgba(root.tempColor(root.cpuTempC).r, root.tempColor(root.cpuTempC).g, root.tempColor(root.cpuTempC).b, 0.18)

                        Column {
                            anchors.centerIn: parent
                            spacing: 3

                            DankIcon {
                                name: "device_thermostat"
                                size: 26
                                color: root.tempIconColor(root.cpuTempC)
                                anchors.horizontalCenter: parent.horizontalCenter
                            }

                            StyledText {
                                text: root.formatTemp(root.cpuTempC)
                                font.pixelSize: Theme.fontSizeLarge
                                font.weight: Font.Bold
                                color: root.tempColor(root.cpuTempC)
                                anchors.horizontalCenter: parent.horizontalCenter
                            }

                            StyledText {
                                text: root.tempLabel || "CPU"
                                font.pixelSize: Theme.fontSizeSmall
                                color: Theme.surfaceVariantText
                                anchors.horizontalCenter: parent.horizontalCenter
                            }
                        }
                    }

                    StyledRect {
                        width: (parent.width - Theme.spacingS) / 2
                        height: 84
                        radius: Theme.cornerRadius
                        color: Qt.rgba(Theme.info.r, Theme.info.g, Theme.info.b, 0.18)

                        Column {
                            anchors.centerIn: parent
                            spacing: 3

                            DankIcon {
                                name: "toys_fan"
                                size: 26
                                color: root.fanRpm >= 0 ? Theme.info : Theme.surfaceVariantText
                                anchors.horizontalCenter: parent.horizontalCenter
                            }

                            StyledText {
                                text: root.formatFan(root.fanRpm)
                                font.pixelSize: Theme.fontSizeLarge
                                font.weight: Font.Bold
                                color: root.fanRpm >= 0 ? Theme.info : Theme.surfaceVariantText
                                anchors.horizontalCenter: parent.horizontalCenter
                            }

                            StyledText {
                                text: root.fanCount > 1 ? "Max fan" : (root.fanLabel || "Fan")
                                font.pixelSize: Theme.fontSizeSmall
                                color: Theme.surfaceVariantText
                                anchors.horizontalCenter: parent.horizontalCenter
                            }
                        }
                    }
                }

                StyledRect {
                    width: parent.width
                    height: temperatureListColumn.implicitHeight + Theme.spacingM * 2
                    radius: Theme.cornerRadius
                    color: Qt.rgba(Theme.surfaceContainerHigh.r, Theme.surfaceContainerHigh.g, Theme.surfaceContainerHigh.b, 0.5)

                    Column {
                        id: temperatureListColumn
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.leftMargin: Theme.spacingM
                        anchors.rightMargin: Theme.spacingM
                        spacing: Theme.spacingS

                        Row {
                            width: parent.width
                            spacing: Theme.spacingS

                            DankIcon {
                                name: "device_thermostat"
                                size: 20
                                color: root.tempIconColor(root.cpuTempC)
                                anchors.verticalCenter: parent.verticalCenter
                            }

                            StyledText {
                                text: "Detected Temperatures"
                                font.pixelSize: Theme.fontSizeMedium
                                font.weight: Font.Bold
                                color: Theme.surfaceText
                                anchors.verticalCenter: parent.verticalCenter
                            }
                        }

                        Repeater {
                            model: temperaturesModel

                            delegate: Row {
                                required property string device
                                required property string label
                                required property real tempC
                                required property string path

                                width: temperatureListColumn.width
                                height: Math.max(tempNameColumn.implicitHeight, tempValueText.implicitHeight)
                                spacing: Theme.spacingS

                                Column {
                                    id: tempNameColumn
                                    width: parent.width - tempValueIcon.width - tempValueText.width - Theme.spacingS * 2
                                    spacing: 1
                                    anchors.verticalCenter: parent.verticalCenter

                                    StyledText {
                                        width: parent.width
                                        text: device + "  " + label
                                        font.pixelSize: Theme.fontSizeSmall
                                        color: Theme.surfaceText
                                        elide: Text.ElideRight
                                    }

                                    StyledText {
                                        width: parent.width
                                        text: path
                                        font.pixelSize: Theme.fontSizeSmall
                                        color: Theme.surfaceVariantText
                                        elide: Text.ElideMiddle
                                    }
                                }

                                DankIcon {
                                    id: tempValueIcon
                                    name: "device_thermostat"
                                    size: 20
                                    color: root.tempIconColor(tempC)
                                    anchors.verticalCenter: parent.verticalCenter
                                }

                                StyledText {
                                    id: tempValueText
                                    text: root.formatTemp(tempC)
                                    font.pixelSize: Theme.fontSizeMedium
                                    font.weight: Font.Bold
                                    color: root.tempColor(tempC)
                                    anchors.verticalCenter: parent.verticalCenter
                                }
                            }
                        }
                    }
                }

                StyledRect {
                    visible: fansModel.count > 0
                    width: parent.width
                    height: fanListColumn.implicitHeight + Theme.spacingM * 2
                    radius: Theme.cornerRadius
                    color: Qt.rgba(Theme.info.r, Theme.info.g, Theme.info.b, 0.10)

                    Column {
                        id: fanListColumn
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.leftMargin: Theme.spacingM
                        anchors.rightMargin: Theme.spacingM
                        spacing: Theme.spacingS

                        Row {
                            width: parent.width
                            spacing: Theme.spacingS

                            DankIcon {
                                name: "toys_fan"
                                size: 20
                                color: Theme.info
                                anchors.verticalCenter: parent.verticalCenter
                            }

                            StyledText {
                                text: "Fans"
                                font.pixelSize: Theme.fontSizeMedium
                                font.weight: Font.Bold
                                color: Theme.surfaceText
                                anchors.verticalCenter: parent.verticalCenter
                            }
                        }

                        Repeater {
                            model: fansModel

                            delegate: Row {
                                required property string label
                                required property int rpm

                                width: fanListColumn.width
                                height: Math.max(fanLabelText.implicitHeight, fanValueText.implicitHeight)
                                spacing: Theme.spacingS

                                StyledText {
                                    id: fanLabelText
                                    width: parent.width - fanValueText.width - Theme.spacingS
                                    text: label
                                    font.pixelSize: Theme.fontSizeSmall
                                    color: Theme.surfaceText
                                    elide: Text.ElideRight
                                    anchors.verticalCenter: parent.verticalCenter
                                }

                                StyledText {
                                    id: fanValueText
                                    text: root.formatFan(rpm)
                                    font.pixelSize: Theme.fontSizeMedium
                                    font.weight: Font.Bold
                                    color: Theme.info
                                    anchors.verticalCenter: parent.verticalCenter
                                }
                            }
                        }
                    }
                }

                StyledRect {
                    width: parent.width
                    height: detailsColumn.implicitHeight + Theme.spacingM * 2
                    radius: Theme.cornerRadius
                    color: Qt.rgba(Theme.surfaceContainerHigh.r, Theme.surfaceContainerHigh.g, Theme.surfaceContainerHigh.b, 0.5)

                    Column {
                        id: detailsColumn
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.leftMargin: Theme.spacingM
                        anchors.rightMargin: Theme.spacingM
                        spacing: Theme.spacingXS

                        StyledText {
                            width: parent.width
                            text: "Sensors"
                            font.pixelSize: Theme.fontSizeSmall
                            color: Theme.surfaceVariantText
                        }

                        StyledText {
                            width: parent.width
                            text: "CPU: " + (root.cpuSensorName || "unknown") + (root.cpuSensorPath ? "  " + root.cpuSensorPath : "")
                            font.pixelSize: Theme.fontSizeSmall
                            color: Theme.surfaceText
                            elide: Text.ElideMiddle
                        }

                        StyledText {
                            width: parent.width
                            text: "Fan: " + (root.sensorName || "unknown") + (root.sensorPath ? "  " + root.sensorPath : "")
                            font.pixelSize: Theme.fontSizeSmall
                            color: Theme.surfaceText
                            elide: Text.ElideMiddle
                        }

                        StyledText {
                            width: parent.width
                            text: root.lastUpdated ? "Updated " + root.lastUpdated : ""
                            font.pixelSize: Theme.fontSizeSmall
                            color: Theme.surfaceVariantText
                        }
                    }
                }
            }
        }
    }
}
