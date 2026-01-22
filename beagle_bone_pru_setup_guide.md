# BeagleBone PRU Setup Guide

This document explains how to **check, install, and validate the PRU (Programmable Real‑time Unit) toolchain** on a BeagleBone (Black / AI / similar) running Debian‑based Linux. It also includes a **basic PRU test program** to confirm everything is working.

---

## 1. Prerequisites

### 1.1 Hardware
- BeagleBone Black / BeagleBone AI / compatible AM335x‑based board
- MicroSD or eMMC with Debian image

### 1.2 OS
- Debian (official BeagleBone images recommended)
- Logged in as a user with `sudo` privileges

### 1.3 Basic Tools
Ensure the system is up to date:

```bash
sudo apt update
sudo apt upgrade -y
```

---

## 2. PRU Compiler / Toolchain Check and Installation

### 2.1 Check if PRU Compiler Is Installed

Check if `clpru` exists:

```bash
which clpru
```

Or verify the version:

```bash
clpru --version
```

✅ If installed, you should see output similar to:

```
PRU Code Generation Tools v2.3.x
```

📌 On some Debian images, the compiler may already exist at:

```bash
/usr/bin/clpru
```

If `clpru` is **not found**, follow the installation steps below.

---

### 2.2 Install TI PRU Code Generation Tools (clpru)

#### Step 1 – Install Prerequisites

```bash
sudo apt update
sudo apt install -y git make gcc g++ wget unzip
```

#### Step 2 – Download and Install TI PRU C Compiler

```bash
cd /opt
sudo mkdir -p ti
cd ti

sudo wget https://software-dl.ti.com/codegen/esd/cgt_public_sw/PRU/2.3.3/ti_cgt_pru_2.3.3_armlinuxa8hf_busybox_installer.sh
sudo chmod +x ti_cgt_pru_2.3.3_armlinuxa8hf_busybox_installer.sh
sudo ./ti_cgt_pru_2.3.3_armlinuxa8hf_busybox_installer.sh
```

When prompted for the installation path, enter:

```
/usr/share/ti/cgt-pru
```

#### Step 3 – Verify Installation

```bash
/usr/share/ti/cgt-pru/bin/clpru --version
```

Expected output:

```
PRU Code Generation Tools v2.3.3
```

---

## 3. Install PRU Software Support Package (PSSP)

The PRU Software Support Package provides:
- PRU headers
- Examples
- Libraries
- Documentation

### 3.1 Download PSSP from TI Git Repository

```bash
cd /usr/lib/ti/
sudo git clone https://git.ti.com/git/pru-software-support-package/pru-software-support-package.git
```

### 3.2 Verify Installation

```bash
ls /usr/lib/ti/pru-software-support-package/
```

You should see directories like:

```
include/  examples/  labs/  lib/  documentation/
```

---

## 4. Set Environment Variables

To make PRU tools available system‑wide, add the following to your `.bashrc`:

```bash
echo 'export PRU_CGT=/usr/share/ti/cgt-pru' | tee -a ~/.bashrc
echo 'export PRU_SUPPORT=/usr/lib/ti/pru-software-support-package' | tee -a ~/.bashrc
echo 'export PATH=$PATH:$PRU_CGT/bin' | tee -a ~/.bashrc
```

Apply the changes:

```bash
source ~/.bashrc
```

Verify:

```bash
echo $PRU_CGT
echo $PRU_SUPPORT
which clpru
```

---

## 5. PRU Test Sample Code (Blink Example)

This example toggles an output pin from **PRU0** to verify compilation and execution.

### 5.1 Create Test Project Directory

```bash
mkdir -p ~/pru_test
cd ~/pru_test
```

### 5.2 PRU C Source Code (`main.c`)

```c
#include <stdint.h>
#include <pru_cfg.h>
#include "resource_table_empty.h"

volatile register uint32_t __R30;

void main(void)
{
    CT_CFG.SYSCFG_bit.STANDBY_INIT = 0; // Enable OCP master port

    while (1)
    {
        __R30 ^= (1 << 0);   // Toggle PRU0 R30 bit 0
        __delay_cycles(200000000);
    }
}
```

---

### 5.3 Compile the PRU Code

```bash
clpru \
  --include_path=$PRU_SUPPORT/include \
  --include_path=$PRU_SUPPORT/include/am335x \
  --define=am3359 \
  --define=PRU0 \
  --endian=little \
  --hardware_mac=on \
  --obj_directory=./ \
  --output_file=pru0.out \
  main.c
```

If successful, you will get:

```
pru0.out
```

---

## 6. Load and Run PRU Program

### 6.1 Enable PRU RemoteProc

```bash
ls /sys/class/remoteproc/
```

Typically:
- `remoteproc1` → PRU0
- `remoteproc2` → PRU1

### 6.2 Load Firmware

```bash
sudo cp pru0.out /lib/firmware/am335x-pru0-fw
```

### 6.3 Start PRU0

```bash
echo start | sudo tee /sys/class/remoteproc/remoteproc1/state
```

### 6.4 Stop PRU0

```bash
echo stop | sudo tee /sys/class/remoteproc/remoteproc1/state
```

---

## 7. Validation

- Observe GPIO pin toggling (via oscilloscope or LED)
- Check kernel messages:

```bash
dmesg | tail
```

---

## 8. Common Issues & Tips

| Issue | Fix |
|-----|-----|
| `clpru: command not found` | Verify PATH and PRU_CGT |
| PRU not starting | Check remoteproc mapping |
| No GPIO toggle | Verify pin muxing |

---

## 9. References

- TI PRU Software Support Package
- BeagleBone PRU RemoteProc Documentation
- TI PRU C Compiler User Guide

---

✅ **You now have a working PRU development environment on BeagleBone.**

