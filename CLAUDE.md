# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Project Overview

XMOS USB Audio reference designs - USB Audio Class 1.0/2.0 compliant firmware for xCORE-200 (XS2) and xCORE.ai (XS3) microcontrollers. Supports sample rates up to 384kHz with features including S/PDIF, ADAT, MIDI, DSD, and mixer functionality.

## Build System

This project uses CMake with the XMOS XTC toolchain (version 15.3.1 required).

### Building Applications

```bash
# Set environment (required)
export XMOS_CMAKE_PATH=/path/to/xmos/cmake

# Build specific application and config
cmake -B build -DCMAKE_TOOLCHAIN_FILE=$XMOS_CMAKE_PATH/xs3a.cmake
cmake --build build --target app_usb_aud_xk_316_mc_2AMi8o8xxxxxx

# Legacy xmake build (from app directory)
cd app_usb_aud_xk_316_mc && xmake all
```

### Build Configurations Naming Scheme

Format: `{AudioClass}{SyncMode}{I2SMode}i{InCh}o{OutCh}{MIDI}{SPDIFin}{SPDIFout}{ADATin}{ADATout}{DSD}[_suffix]`

- Audio Class: `1` or `2`
- Sync Mode: `A`(sync), `S`(ync), `D`(adaptive)
- I2S Mode: `M`(aster) or `S`(lave)
- Features: `m`=enabled, `x`=disabled

Example: `2AMi10o10xssxxx` = Audio Class 2.0, Async, I2S Master, 10in/10out, no MIDI, S/PDIF in+out, no ADAT

### Build Configuration Types

- `configs_build.cmake` - Build-only tested configs (require `BUILD_TESTED_CONFIGS=ON`)
- `configs_partial.cmake` - Partially tested configs
- `configs_test.cmake` - Testing-only configs
- `configs_hibw.cmake` - High bandwidth configs (xk_316_mc only)

## Application Structure

Each `app_usb_aud_*` directory contains:

- `src/core/` - Required files:
  - `*.xn` - Board hardware description with port definitions
  - `xua_conf.h` - Configuration defines (channels, features, frequencies, USB descriptors)
- `src/extensions/` - Board-specific extensions:
  - `audiohw.xc` - CODEC/DAC/ADC initialization and sample rate configuration
  - Other optional extensions (HID, audio stream hooks, etc.)

### Key Configuration Defines (xua_conf.h)

- `MIDI`, `XUA_SPDIF_TX_EN`, `XUA_SPDIF_RX_EN`, `XUA_ADAT_TX_EN`, `XUA_ADAT_RX_EN` - Feature enables
- `I2S_CHANS_DAC`, `I2S_CHANS_ADC` - I2S channel counts
- `NUM_USB_CHAN_IN`, `NUM_USB_CHAN_OUT` - USB streaming channels
- `MIN_FREQ`, `MAX_FREQ` - Sample rate range
- `MCLK_441`, `MCLK_48` - Master clock frequencies
- `AUDIO_CLASS` - 1 or 2
- `XUA_POWERMODE` - Bus or self-powered

## Dependencies

Defined in `deps.cmake`. Main libraries:
- `lib_xua` - USB Audio framework
- `lib_board_support` - Board-specific support
- `lib_i2c`, `lib_i2s` - Communication protocols

## Testing

Tests use pytest with hardware-in-the-loop testing requiring XTAGs and audio analyzer harness.

```bash
# Install requirements
pip install -r tests/requirements.txt

# Run tests (specify XTAG IDs)
pytest -o xk_316_mc_dut=<XTAG_ID> -o xk_316_mc_harness=<HARNESS_ID>

# Filter by test/config
pytest -k "analogue_output and 2AMi10o10xssxxx"

# Test levels: smoke (default), nightly, weekend
pytest --level nightly
```

Tests require pre-built application binaries in `app_*/bin/` directories.

## Language Notes

Source files use `.xc` extension (XC language - C-based with concurrency extensions for xCORE). Standard C headers (`.h`) define configuration and interfaces.

## Comandos de Flasheo y Diagnóstico (XK-AUDIO-316-MC-AB)

### Verificar dispositivos conectados
```bash
sudo xflash --list-devices
```

### Flashear firmware a la placa
```bash
sudo -E xflash --factory <ruta_al_archivo.xe>
```

**Notas importantes:**
- `sudo` es necesario en macOS por permisos USB
- `-E` preserva las variables de entorno (necesario para que xflash encuentre los archivos XN del toolchain)
- `--factory` escribe el firmware en la flash de fábrica

### Último firmware flasheado (Hidrophone Differential)
```
app_usb_aud_xk_316_mc/bin/2AMi4o8xxxxxx_hydro/app_usb_aud_xk_316_mc_2AMi4o8xxxxxx_hydro.xe
```

Comando exacto utilizado:
```bash
sudo -E xflash --factory app_usb_aud_xk_316_mc/bin/2AMi4o8xxxxxx_hydro/app_usb_aud_xk_316_mc_2AMi4o8xxxxxx_hydro.xe
```
