# System Resources

CPU and RAM usage in the Omarchy bar. Click for a monitor popup: processes (search, sort, kill), sensors, fans, GPU, storage and power profile.

![Preview](preview.png)

The interface text is in Indonesian.

## Install

    omarchy plugin add https://github.com/rafaelnuansa/omarchy-resources.git --enable

## Remove

    omarchy plugin remove rafael.resources

## Dependencies

Omarchy 4.6+, `procps-ng`, `util-linux` 2.42+ (`getino`, `kill PID:inode`), `pciutils`, `power-profiles-daemon`. `nvidia-smi` is optional, for NVIDIA details.
Sensors that a machine does not have are left out.

## Test

    node test.js && ./test.sh
