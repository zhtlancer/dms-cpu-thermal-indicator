pragma ComponentBehavior: Bound
import QtQuick
import qs.Common
import qs.Modules.Plugins
import qs.Widgets

PluginSettings {
    id: root
    pluginId: "cpuThermalIndicator"

    StyledText {
        width: parent.width
        text: "CPU Thermal Indicator"
        font.pixelSize: Theme.fontSizeLarge
        font.weight: Font.Bold
        color: Theme.surfaceText
    }

    StyledText {
        width: parent.width
        text: "Shows the current CPU temperature and fan speed from Linux hwmon."
        font.pixelSize: Theme.fontSizeSmall
        color: Theme.surfaceVariantText
        wrapMode: Text.WordWrap
    }

    SliderSetting {
        settingKey: "updateInterval"
        label: "Update Interval"
        description: "How often to poll hwmon values"
        defaultValue: 2
        minimum: 1
        maximum: 10
        unit: "s"
    }

    SelectionSetting {
        settingKey: "sensorProvider"
        label: "Fan Sensor Source"
        description: "How to locate the hwmon directory used for fan speeds"
        options: [
            { label: "ThinkPad hwmon (recommended)", value: "thinkpad" },
            { label: "Auto detect", value: "auto" },
            { label: "Current /sys/class/hwmon/hwmon4", value: "hwmon4" },
            { label: "CPU coretemp", value: "coretemp" }
        ]
        defaultValue: "thinkpad"
    }

    SelectionSetting {
        settingKey: "cpuTemperatureSource"
        label: "CPU Temperature Source"
        description: "Where the compact CPU temperature value is read from"
        options: [
            { label: "CPU coretemp (recommended)", value: "coretemp" },
            { label: "Fan sensor hwmon", value: "fanSensor" },
            { label: "Current /sys/class/hwmon/hwmon4", value: "hwmon4" },
            { label: "Auto detect", value: "auto" }
        ]
        defaultValue: "coretemp"
    }

    SelectionSetting {
        settingKey: "displayMode"
        label: "Display Mode"
        description: "Show temperature only or temperature plus fan speed"
        options: [
            { label: "Temperature + fan", value: "separate" },
            { label: "Temperature only", value: "temperature" },
            { label: "Fan only", value: "fan" }
        ]
        defaultValue: "separate"
    }

    SelectionSetting {
        settingKey: "temperatureUnit"
        label: "Temperature Unit"
        description: "Unit used for temperature display"
        options: [
            { label: "Celsius (°C)", value: "celsius" },
            { label: "Fahrenheit (°F)", value: "fahrenheit" }
        ]
        defaultValue: "celsius"
    }
}
