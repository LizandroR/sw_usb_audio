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

## Raspberry Pi de Pruebas (URNControl)

**Hostname:** URNControl
**Usuario:** pi
**Contraseña:** capta004
**IP Local:** 192.168.4.94
**IPv6:** fdb7:3813:37ed:1:a38f:56a8:829c:dbe6

### Conexión SSH desde Mac:
```bash
ssh pi@192.168.4.94
```

### Copiar archivos a la RPi:
```bash
scp archivo.py pi@192.168.4.94:/home/pi/
```

---

## Proyecto: Ultrasonic Watermark para Hidrófonos

### Estado Actual del Proyecto

| Componente | Estado | Notas |
|------------|--------|-------|
| Tabla de seno | ✅ Corregida | Valores verificados en puntos críticos |
| DDS 21kHz | ✅ Funciona | Verificado en espectrograma (21,070 Hz @ -16.5dB) |
| OOK modulación | ✅ Restaurado | bit=1 → tono, bit=0 → silencio |
| Nivel -50dB | ✅ Configurado | Divisor 316 |
| Firmware | ✅ Flasheado | Versión `_hydro_wm` |
| Decoder Python | ✅ Funcionando | 98.5% confianza, 64/65 mensajes válidos |

### Especificaciones Técnicas del Watermark

```
Portadora:     21,000 Hz (ultrasónico)
Modulación:    OOK (On-Off Keying)
Bit rate:      1,000 bps (1 bit/ms)
Nivel:         -50 dB (divisor 316)
Mensaje:       [SYNC 32b][CLIENT_ID 32b][PAYLOAD 48b][CRC-16] = 128 bits
SYNC pattern:  0xAC0571CA ("ACUSTICA")
Payload:       "MARINA" (default)
```

### DDS - Síntesis Digital Directa

**Fórmula fundamental:**
```
f_out = (M × f_clk) / 2^n

Donde:
- f_out = frecuencia de salida (21,000 Hz)
- M = tuning word / phase increment
- f_clk = sample rate (192,000 Hz)
- n = bits del phase accumulator (8 para tabla de 256)
```

**Cálculo para 21kHz @ 192kHz:**
```
phase_increment = (21000 × 256) / 192000 = 28
```

### Tabla de Seno (24-bit MSB-aligned)

**Fórmula:** `sin(2π × i/256) × 0x7FFFFF00`

| Index | Ángulo | Valor Correcto |
|-------|--------|----------------|
| 0 | 0° | 0x00000000 |
| 64 | 90° | 0x7FFFFF00 (máximo) |
| 128 | 180° | 0x00000000 (cero) |
| 192 | 270° | 0x80000100 (mínimo) |

**Bug corregido:** La tabla original tenía valores incorrectos (ej: índice 64 era 0x14C8760C en vez de 0x7FFFFF00 = solo 16% del valor correcto).

### Archivos del Proyecto

```
app_usb_aud_xk_316_mc/
├── src/extensions/
│   ├── user_buffer_management.xc  # Procesamiento diferencial + watermark
│   ├── watermark_ultrasonic.h     # Header del módulo
│   └── watermark_ultrasonic.xc    # Implementación DDS + OOK
├── CMakeLists.txt                 # Config 2AMi4o8xxxxxx_hydro_wm
decoder_watermark.py               # Decoder Python (bandpass + Hilbert + correlación)
ROADMAP_ULTRASONIC_WATERMARK.md    # Documentación completa
```

### Compilar y Flashear

```bash
# Compilar versión con watermark
cmake --build build --target app_usb_aud_xk_316_mc_2AMi4o8xxxxxx_hydro_wm

# Flashear
sudo -E xflash --factory app_usb_aud_xk_316_mc/bin/2AMi4o8xxxxxx_hydro_wm/app_usb_aud_xk_316_mc_2AMi4o8xxxxxx_hydro_wm.xe
```

### Probar Decoder

```bash
# En la RPi (URNControl)
python3 /home/pi/decoder_watermark.py /home/pi/test_watermark.wav --verbose

# Copiar decoder a RPi
scp decoder_watermark.py pi@192.168.4.94:/home/pi/
```

### Mejoras del Decoder (v0.2 - 2025-01-05)

**Problema original:** Tasa de error 1.56% (2 bits erróneos de 128)
- Payload decodificaba como "MaZINA" en vez de "MARINA"
- Causa: threshold basado en media era sensible al ratio de 1s/0s

**Solución implementada:**

1. **Muestreo del centro del bit (50%)**
   ```python
   # Antes: promediaba todo el período del bit (incluye transiciones OOK)
   # Ahora: muestrea solo el centro 50%, evitando transiciones
   center_window = samples_per_bit // 2
   offset = samples_per_bit // 4
   ```

2. **Threshold híbrido (Otsu + Mean) / 2**
   ```python
   # Combina el óptimo estadístico (Otsu) con la estimación basada en señal (Mean)
   threshold = (threshold_otsu + threshold_mean) / 2
   # Resultado: 0.004067 (entre Otsu=0.003741 y Mean=0.004394)
   ```

**Resultado:** 98.5% de confianza, 64/65 mensajes válidos con CRC correcto

### Referencias Técnicas Consultadas

| Fuente | Técnica | Relevancia |
|--------|---------|------------|
| [ggwave](https://github.com/ggerganov/ggwave) | FSK multi-frecuencia, Reed-Solomon, SYNC markers | Patrón SYNC similar a 0xAC0571CA |
| [ultrasonic-communication](https://github.com/araobp/ultrasonic-communication) | Chirp modulation, STM32+FFT 2048 | Chirp mejor que FSK en ruido (alternativa si OOK falla) |
| [DeepBlueEmbedded](https://deepbluembedded.com/sine-lookup-table-generator-calculator/) | Generador de tablas de seno | Fórmula: `(sin(i/N×2π)+1)/2 × range` |
| [DDS GitHub](https://github.com/samiyaalizaidi/Direct-Digital-Synthesizer) | Phase accumulator, Verilog | FCW = (2^N × f_out) / f_clk |
| [Analog Devices](https://www.analog.com/en/resources/analog-dialogue/articles/all-about-direct-digital-synthesis.html) | Teoría DDS completa | Referencia canónica |

### Alternativas de Modulación (si OOK no funciona)

1. **Chirp:** Mejor SNR en ambientes ruidosos (proyecto ultrasonic-communication)
2. **FSK multi-tono:** Más robusto pero requiere FFT en decoder (ggwave)
3. **DSSS:** Spread spectrum para máxima robustez (más complejo)
