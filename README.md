# CPU Thermal Indicator

A DankBar widget plugin that displays CPU temperature and fan speed from Linux
hwmon files.

![Screenshot](screenshot.png)

Clicking the widget opens a detail view with every readable temperature sensor
found under `/sys/class/hwmon` and separate RPM rows for each fan on the selected
hwmon device.

## Data Source

The target machine currently exposes these values under:

| Value | Example source |
| --- | --- |
| CPU temperature | `coretemp` hwmon, preferably `Package id 0` |
| Fan speed | `/sys/class/hwmon/hwmon4/fan1_input`, `/sys/class/hwmon/hwmon4/fan2_input` |

Because `hwmon4` can change between boots, the plugin defaults to finding the
fan device by hwmon `name` (`thinkpad`) instead of hard-coding the number. The
settings page also provides `Auto detect`, `Current hwmon4`, and `coretemp`
fallbacks.

The compact CPU temperature display has its own source setting. It defaults to
`coretemp`, while fan speeds continue to use the selected fan hwmon device,
usually `thinkpad` on this machine.

## Settings

| Setting | Description | Default |
| --- | --- | --- |
| Update Interval | Polling frequency in seconds | 2 sec |
| Fan Sensor Source | How to locate the hwmon directory for fans | ThinkPad hwmon |
| CPU Temperature Source | Where the compact CPU temperature value is read from | CPU coretemp |
| Display Mode | Temperature, fan, or both | Temperature + fan |
| Temperature Unit | Display temperature as Celsius or Fahrenheit | Celsius |

## Notes

Temperature values in hwmon are usually millidegrees Celsius, so `66000` is
displayed as `66 °C` or `151 °F` depending on the selected unit. Fan values are
displayed as RPM.
