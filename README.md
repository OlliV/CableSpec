# CableSpec

A macOS app that shows what your USB-C cables can actually do: data speed, power rating, video and Thunderbolt support, length, and USB-IF certification. It reads them from the cable's e-marker chip. It also shows what's on the other end, the live link speed, and power flowing in or out of each port.

![CableSpec showing an e-marked 5 Gbps / 60 W cable connected to an external SSD](docs/screenshot.jpg)

## Build

Needs only the Xcode Command Line Tools (macOS 14+, Apple silicon).

```bash
./build-app.sh
open build/CableSpec.app
```

`.build/release/CableSpec --dump` prints the same information as text.

## How it works

Apple's port drivers publish each port's USB Power Delivery state in the IORegistry. Once a cable has something on both ends, the port asks the cable's e-marker for its identity (SOP′ Discover Identity). macOS stores the reply under `Port-USB-C@N/CC/SOP'` → `Metadata` → `VDOs`. CableSpec decodes those VDOs using the USB PD 3.x spec. No special permissions are needed.

## Limits

- Cables without an e-marker report nothing. They are limited to 3 A (60 W), and their speed is unknown.
- The e-marker is the maker's claim, not a measurement. CableSpec flags mismatches it can detect, such as a link running faster than rated, or a "passive" cable too long to be passive.
- A cable with nothing on the far end can only be detected as "e-marked". Its specs aren't read until both ends are connected.
- The register-level "cable only" detection assumes the Apple/TI port controller found on Apple silicon Macs.
