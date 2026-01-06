# Comandos de Trabajo - XK-AUDIO-316-MC-AB

Este archivo contiene comandos específicos de flasheo, compilación y rutas de firmware para el flujo de trabajo actual.

---

## Comandos Generales de Flasheo

### Verificar dispositivos conectados
```bash
sudo xflash --list-devices
```

### Comando base para flashear
```bash
sudo -E xflash --factory <ruta_al_archivo.xe>
```

**Notas importantes:**
- `sudo` es necesario en macOS por permisos USB
- `-E` preserva las variables de entorno (necesario para que xflash encuentre los archivos XN del toolchain)
- `--factory` escribe el firmware en la flash de fábrica

---

## Configuraciones de Firmware Disponibles

### 1. Hidrophone Differential (sin watermark)
**Config:** `2AMi4o8xxxxxx_hydro`
**Descripción:** Procesamiento diferencial de 4 pares de hidrófonos balanceados (8 ADC → 4 canales USB)

```bash
# Compilar
cmake --build build --target app_usb_aud_xk_316_mc_2AMi4o8xxxxxx_hydro

# Flashear
sudo -E xflash --factory app_usb_aud_xk_316_mc/bin/2AMi4o8xxxxxx_hydro/app_usb_aud_xk_316_mc_2AMi4o8xxxxxx_hydro.xe
```

### 2. Hidrophone Differential + Watermark
**Config:** `2AMi4o8xxxxxx_hydro_wm`
**Descripción:** Procesamiento diferencial + watermark ultrasónico a 21kHz con modulación OOK

```bash
# Compilar
cmake --build build --target app_usb_aud_xk_316_mc_2AMi4o8xxxxxx_hydro_wm

# Flashear
sudo -E xflash --factory app_usb_aud_xk_316_mc/bin/2AMi4o8xxxxxx_hydro_wm/app_usb_aud_xk_316_mc_2AMi4o8xxxxxx_hydro_wm.xe
```

**Características del Watermark:**
- Portadora: 21,000 Hz (ultrasónico)
- Modulación: Soft OOK (transiciones suaves al 15%)
- Bit rate: 1,000 bps
- Nivel: -50 dB
- Mensaje: SYNC + CLIENT_ID + "MARINA" + CRC-16

---

## Comandos del Decoder (Python)

### En la Raspberry Pi (URNControl)
```bash
# Ejecutar decoder con verbose
python3 /home/pi/decoder_watermark.py /home/pi/test_watermark.wav --verbose

# Ejecutar con visualización (requiere matplotlib)
python3 /home/pi/decoder_watermark.py /home/pi/test_watermark.wav --plot
```

### Copiar decoder a la RPi
```bash
scp decoder_watermark.py pi@192.168.4.94:/home/pi/
```

### Copiar archivo de audio desde la RPi
```bash
scp pi@192.168.4.94:/home/pi/test_watermark.wav ./
```

---

## Historial de Firmware Flasheado

| Fecha | Config | Descripción |
|-------|--------|-------------|
| 2025-01-05 | `2AMi4o8xxxxxx_hydro_wm` | Watermark con Soft OOK |
| 2025-01-04 | `2AMi4o8xxxxxx_hydro` | Solo diferencial, sin watermark |

---

## Troubleshooting

### Error: "No XMOS device found"
```bash
# Verificar que la placa está conectada
sudo xflash --list-devices

# Si no aparece, desconectar/reconectar USB
```

### Error: "Cannot find XN file"
```bash
# Asegurar que las variables de entorno están configuradas
export XMOS_CMAKE_PATH=/path/to/xmos/cmake
sudo -E xflash ...  # -E es crucial
```
