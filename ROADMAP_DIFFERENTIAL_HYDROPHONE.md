# Roadmap: Implementación de Procesamiento Diferencial para Hidrófonos

**Proyecto:** sw_usb_audio (Fork LizandroR)
**Placa:** XK-AUDIO-316-MC-AB
**Aplicación:** Hidrofonía submarina con hidrófonos balanceados
**Fecha de inicio:** 2025-12-19

---

## Resumen Técnico (CORREGIDO v2)

| Parámetro | Valor |
|-----------|-------|
| Resolución | 24-bit |
| Frecuencia máxima | 192kHz |
| Canales ADC (entrada física) | 8 (4 pares Hot/Cold) |
| **Canales USB (salida al host)** | **4 (diferenciales procesados)** |
| Manejo de overflow | Saturación |
| Build config | `2AMi4o8xxxxxx_hydro` |

### Mapeo de Canales (CORREGIDO v2)

```
ENTRADA (8 canales ADC desde I2S):
  ADC 0 = Hidrófono 1 Hot(+)
  ADC 1 = Hidrófono 1 Cold(-)
  ADC 2 = Hidrófono 2 Hot(+)
  ADC 3 = Hidrófono 2 Cold(-)
  ADC 4 = Hidrófono 3 Hot(+)
  ADC 5 = Hidrófono 3 Cold(-)
  ADC 6 = Hidrófono 4 Hot(+)
  ADC 7 = Hidrófono 4 Cold(-)

SALIDA (4 canales USB):
  USB Canal 0 = ADC0 - ADC1 = Hidrófono 1 (diferencial)
  USB Canal 1 = ADC2 - ADC3 = Hidrófono 2 (diferencial)
  USB Canal 2 = ADC4 - ADC5 = Hidrófono 3 (diferencial)
  USB Canal 3 = ADC6 - ADC7 = Hidrófono 4 (diferencial)
```

---

## Bloque 1: Preparación del Entorno ✅ COMPLETADO

### 1.1 Verificar herramientas de desarrollo
- [x] Confirmar instalación de XMOS XTC Tools 15.3.1
- [x] Verificar variable de entorno `XMOS_CMAKE_PATH`
- [x] Verificar CMake >= 3.21 instalado (CMake 4.2.1)

### 1.2 Preparar repositorio
- [x] Crear rama de trabajo `feature/differential-hydrophone`
- [x] Sincronizar con upstream si es necesario

### 1.3 Verificar dependencias
- [x] Confirmar que lib_xua está disponible
- [x] Confirmar que lib_board_support está disponible
- [x] Ejecutar build de prueba de configuración base (2AMi8o8xxxxxx.xe - 2.9MB)

---

## Bloque 2: Análisis y Diseño Detallado ✅ COMPLETADO

### 2.1 Revisar código existente
- [x] Analizar `user_buffer_management.xc` actual
- [x] Analizar flujo de datos en `xua_conf.h`
- [x] Documentar formato exacto de samples (MSB-aligned 24-bit en 32-bit)

### 2.2 Diseñar la solución
- [x] Definir función de saturación para 24-bit
- [x] Definir lógica de procesamiento diferencial
- [x] Definir manejo de canales auxiliares (1,3,5,7)

### 2.3 Crear especificación técnica
- [x] Documentar interfaz de `UserBufferManagement()`
- [x] Documentar interfaz de `UserBufferManagementInit()`
- [x] Definir constantes y macros necesarias

### Especificación Técnica Detallada

#### Configuración Confirmada (xua_conf.h)
| Parámetro | Valor | Descripción |
|-----------|-------|-------------|
| `I2S_CHANS_ADC` | 8 | Canales de entrada desde ADCs PCM1865 |
| `I2S_CHANS_DAC` | 8 | Canales de salida hacia DACs PCM5122 |
| `NUM_USB_CHAN_IN` | 8 | Canales USB de dispositivo a host |
| `MAX_FREQ` | 192000 | Frecuencia máxima (192kHz) |
| `MIN_FREQ` | 44100 | Frecuencia mínima (44.1kHz) |
| `XUA_I2S_N_BITS` | 32 | Bits por canal en I2S |
| `STREAM_FORMAT_INPUT_1_RESOLUTION_BITS` | 24 | Resolución de audio |

#### Formato de Samples (Crítico)
```
Formato: 24-bit signed en contenedor de 32-bit unsigned
Alineación: MSB-aligned (Most Significant Bit)

Estructura del sample de 32 bits:
┌──────────────────────────────────────────────────────┐
│ Bit 31        Bit 8 │ Bit 7             Bit 0 │
│ ← Audio 24-bit    → │ ← Padding (zeros)     → │
└──────────────────────────────────────────────────────┘

Rango válido (MSB-aligned):
  MAX_POSITIVE = 0x7FFFFF00 = +8388607 << 8
  MIN_NEGATIVE = 0x80000000 = -8388608 << 8

Nota: Al tratar como int32_t, la alineación MSB permite
      aritmética directa sin desplazamientos previos.
```

#### API de UserBufferManagement
```c
// Archivo: lib_xua/lib_xua/api/xua_audiohub.h

// Llamada una vez al inicio (para inicialización)
void UserBufferManagementInit(unsigned sampFreq);

// Llamada a la frecuencia de muestreo (e.g., 192000 veces/segundo)
void UserBufferManagement(
    unsigned sampsFromUsbToAudio[],  // Host → DAC (no usamos)
    unsigned sampsFromAudioToUsb[]   // ADC → Host (procesamos aquí)
);
```

#### Algoritmo de Saturación
```c
// Límites para 24-bit MSB-aligned en 32-bit
#define SAMPLE_MAX_24BIT  (0x7FFFFF00)  // +8388607 << 8
#define SAMPLE_MIN_24BIT  (0x80000000)  // -8388608 << 8

static inline int saturate_24bit_msb(long long val) {
    if (val > (int)SAMPLE_MAX_24BIT) return SAMPLE_MAX_24BIT;
    if (val < (int)SAMPLE_MIN_24BIT) return SAMPLE_MIN_24BIT;
    return (int)val;
}
```

#### Flujo de Procesamiento Diferencial
```
Para cada frame de audio (a frecuencia de muestreo):

  ADC Input (8 canales unsigned):
  ┌─────────────────────────────────────────────────────────────┐
  │ [0]=Hot1  [1]=Cold1  [2]=Hot2  [3]=Cold2  ...  [6]=Hot4  [7]=Cold4 │
  └─────────────────────────────────────────────────────────────┘
                              ↓
                    Procesamiento Diferencial
                              ↓
  USB Output (8 canales unsigned):
  ┌─────────────────────────────────────────────────────────────┐
  │ [0]=Diff1  [1]=0  [2]=Diff2  [3]=0  [4]=Diff3  [5]=0  [6]=Diff4  [7]=0 │
  └─────────────────────────────────────────────────────────────┘

  Donde: Diff_n = saturate(Hot_n - Cold_n)
```

---

## Bloque 3: Implementación del Procesamiento Diferencial ✅ COMPLETADO

### 3.1 Crear archivo de procesamiento
- [x] Modificar `app_usb_aud_xk_316_mc/src/extensions/user_buffer_management.xc`
- [x] Implementar macro/función `SATURATE_24BIT(x)`
- [x] Implementar función `UserBufferManagementInit(unsigned sampFreq)`
- [x] Implementar función `UserBufferManagement(unsigned sampsFromUsbToAudio[], unsigned sampsFromAudioToUsb[])`

### 3.2 Lógica del procesamiento diferencial
```c
// Pseudocódigo de referencia:
for cada par (i = 0, 2, 4, 6):
    hot  = sampsFromAudioToUsb[i]      // Canal par (Hot+)
    cold = sampsFromAudioToUsb[i+1]    // Canal impar (Cold-)

    // Convertir a signed, restar, saturar
    diff = saturate_24bit((int32_t)hot - (int32_t)cold)

    sampsFromAudioToUsb[i]   = diff    // Resultado diferencial
    sampsFromAudioToUsb[i+1] = 0       // Canal auxiliar (o cold para debug)
```

### 3.3 Implementar saturación 24-bit
- [x] Definir límites: MAX_24BIT = 0x7FFFFF00, MIN_24BIT = 0x80000000 (MSB-aligned)
- [x] Implementar clamp/saturación eficiente con `long long` para evitar overflow
- [x] Manejar correctamente el formato MSB-aligned

---

## Bloque 4: Configuración de Build ✅ COMPLETADO

### 4.1 Crear configuración específica para hidrófonos
- [x] Agregar nueva configuración en `CMakeLists.txt`: `2AMi8o8xxxxxx_hydro`
- [x] Definir flag `-DDIFFERENTIAL_INPUT=1`
- [x] Heredar flags base de `2AMi8o8xxxxxx`

### 4.2 Verificar configuración de audio
- [x] Confirmar `MAX_FREQ = 192000` (ya configurado)
- [x] Confirmar resolución 24-bit en descriptores USB
- [x] Verificar `I2S_CHANS_ADC = 8`
- [x] Verificar `NUM_USB_CHAN_IN = 8`

### 4.3 Actualizar strings USB (opcional)
- [ ] Considerar cambiar `PRODUCT_STR_A2` a identificar versión hidrófono
- [ ] Evaluar si se necesita PID diferente

---

## Bloque 5: Compilación ✅ COMPLETADO

### 5.1 Compilar firmware
- [x] Ejecutar CMake configure
- [x] Compilar target `app_usb_aud_xk_316_mc_2AMi8o8xxxxxx_hydro`
- [x] Verificar que no hay errores ni warnings críticos

### 5.2 Verificar binario generado
- [x] Confirmar generación de archivo `.xe` (2.9 MB)
- [x] Verificar tamaño del binario (no excede memoria disponible)
- [x] Revisar reporte de uso de recursos

### Resultado de Compilación
```
Binario generado: build/app_usb_aud_xk_316_mc_2AMi8o8xxxxxx_hydro.xe
Tamaño: 2,987,300 bytes (2.9 MB)
Estado: Compilación exitosa sin errores
```

---

## Bloque 6: Pruebas ✅ PARCIALMENTE COMPLETADO

### 6.1 Pruebas en banco (sin hidrófonos)
- [x] Flashear firmware v1 (8 canales) - CORREGIDO
- [x] Verificar enumeración USB correcta (macOS detecta "XMOS xCORE.ai MC UAC2.0")
- [ ] Flashear firmware v2 (4 canales) - PENDIENTE
- [ ] Verificar que se detectan **4 canales** de entrada en Raspberry Pi
- [ ] Grabar y verificar las 4 señales diferenciales

### Comando de flasheo (ACTUALIZADO v2):
```bash
sudo -E xflash --factory app_usb_aud_xk_316_mc/bin/2AMi4o8xxxxxx_hydro/app_usb_aud_xk_316_mc_2AMi4o8xxxxxx_hydro.xe
```

### 6.2 Pruebas con señal de prueba
- [ ] Conectar generador de señal diferencial (si disponible)
- [ ] Inyectar señal conocida en par de canales
- [ ] Verificar que señal diferencial aparece en canal par (0,2,4,6)
- [ ] Verificar cancelación de modo común

### 6.3 Pruebas con hidrófonos reales
- [ ] Conectar hidrófonos balanceados
- [ ] Grabar en ambiente controlado
- [ ] Comparar grabación diferencial vs grabación single-ended
- [ ] Verificar mejora en relación señal/ruido

### 6.4 Pruebas de estrés
- [ ] Probar a diferentes frecuencias de muestreo (44.1k, 48k, 96k, 192k)
- [ ] Grabar por períodos extendidos (estabilidad)
- [ ] Verificar que no hay glitches ni dropouts

---

## Bloque 7: Documentación y Entrega

### 7.1 Documentar cambios
- [ ] Actualizar CHANGELOG con los cambios realizados
- [ ] Documentar uso de la configuración `_hydro`
- [ ] Crear guía de conexión de hidrófonos

### 7.2 Control de versiones
- [ ] Commit final con mensaje descriptivo
- [ ] Merge a rama develop (después de aprobación)
- [ ] Tag de versión si es necesario

### 7.3 Entrega
- [ ] Entregar binario `.xe` compilado
- [ ] Entregar documentación de uso
- [ ] Capacitar en proceso de flasheo si es necesario

---

## Archivos a Modificar/Crear

| Archivo | Acción | Descripción |
|---------|--------|-------------|
| `app_usb_aud_xk_316_mc/src/extensions/user_buffer_management.xc` | Modificar | Implementar procesamiento diferencial |
| `app_usb_aud_xk_316_mc/CMakeLists.txt` | Modificar | Agregar configuración `_hydro` |
| `app_usb_aud_xk_316_mc/src/core/xua_conf.h` | Verificar | Confirmar configuración 24-bit/192kHz |

---

## Comandos de Referencia

```bash
# Crear rama de trabajo
git checkout -b feature/differential-hydrophone

# Configurar build
cmake -B build -DCMAKE_TOOLCHAIN_FILE=$XMOS_CMAKE_PATH/xs3a.cmake

# Compilar configuración hidrófono
cmake --build build --target app_usb_aud_xk_316_mc_2AMi8o8xxxxxx_hydro

# Flashear a la placa (con XTAG conectado)
xflash build/app_usb_aud_xk_316_mc_2AMi8o8xxxxxx_hydro.xe
```

---

## Riesgos y Mitigaciones

| Riesgo | Probabilidad | Mitigación |
|--------|--------------|------------|
| Overflow en resta | Baja (señales submarinas son de baja amplitud) | Implementar saturación |
| Latencia adicional | Muy baja | Procesamiento in-place, sin buffers extra |
| Incompatibilidad con Audacity | Baja | Probar grabación antes de despliegue |
| Ruido digital interno | Media | Verificar en pruebas silenciosas |

---

## Notas Adicionales

- El procesamiento es **en tiempo real** - cada sample se procesa al momento
- No hay latencia adicional significativa
- Los canales auxiliares (1,3,5,7) pueden usarse para debug conectando a `cold` original
- Para máxima inmunidad al ruido, usar cables balanceados de buena calidad

