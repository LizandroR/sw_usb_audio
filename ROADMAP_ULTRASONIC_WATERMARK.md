# Roadmap: Implementación de Audio Watermarking Ultrasónico

**Proyecto:** sw_usb_audio (Fork LizandroR)
**Placa:** XK-AUDIO-316-MC-AB
**Aplicación:** Firma digital de grabaciones de hidrófonos para Acústica Marina SpA
**Fecha de inicio:** 2025-12-30

---

## Resumen Ejecutivo

### ¿Qué es Audio Watermarking Ultrasónico?

Es una técnica para embeber información invisible (inaudible) dentro de una señal de audio. La "firma" se inserta en frecuencias ultrasónicas (>20kHz) que:
- Los humanos no pueden escuchar
- Los equipos de grabación SÍ capturan
- Un software decoder puede extraer y verificar

### Propuesta para Acústica Marina

```
┌─────────────────────────────────────────────────────────────────────────┐
│                    FLUJO DE DATOS CON WATERMARK                         │
├─────────────────────────────────────────────────────────────────────────┤
│                                                                         │
│  [Hidrófonos] → [ADC 8ch] → [Procesamiento Diferencial] → [+ Watermark] │
│                                      ↓                          ↓       │
│                              [4 canales diff]          [Señal 21kHz     │
│                                      ↓                  modulada]       │
│                              [Audio + Firma] → [USB] → [Host graba]     │
│                                                                         │
│  Resultado: Archivo WAV con firma ultrasónica invisible embebida        │
│                                                                         │
└─────────────────────────────────────────────────────────────────────────┘
```

### Beneficios para el Cliente

| Característica | Beneficio |
|----------------|-----------|
| Firma única por cliente | Cada grabación identifica al propietario |
| Inaudible | No afecta calidad del audio científico |
| Hardware-level | Imposible de remover sin degradar señal |
| Verificable | Software decoder confirma autenticidad |
| Trazable | Detecta fugas/piratería de datos |

---

## Análisis Técnico del Documento de Perplexity

### Técnicas Evaluadas

| Técnica | Complejidad | Latencia | Robustez | Elección Prototipo |
|---------|-------------|----------|----------|-------------------|
| **LSB Steganography** | Baja | Mínima | Baja | ❌ No - fácil de remover |
| **Spread Spectrum (tiempo)** | Media | Baja | Media-Alta | ✅ **ELEGIDA** |
| **DCT/DWT (frecuencia)** | Alta | Alta | Alta | ❌ No - requiere FFT |
| **Echo Hiding** | Media | Media | Media | ❌ No - afecta fase |
| **Ultrasonic Carrier** | Media | Baja | Media | ✅ **ELEGIDA** |

### Decisión: Spread Spectrum + Portadora Ultrasónica

**Razones:**
1. Implementable en tiempo real sin FFT
2. Latencia mínima (<1 sample de delay)
3. Funciona directamente en `UserBufferManagement()`
4. Frecuencia ultrasónica (21kHz) inaudible
5. A 192kHz sample rate, 21kHz está bien dentro de Nyquist (96kHz)

---

## Especificación Técnica del Prototipo

### Parámetros del Watermark

| Parámetro | Valor | Justificación |
|-----------|-------|---------------|
| Frecuencia portadora | 21,000 Hz | Ultrasónico, inaudible |
| Modulación | OOK (On-Off Keying) | Simple, robusta |
| Bit rate | 1,000 bps | 1 bit por milisegundo |
| Nivel vs audio | -50 dB | Imperceptible pero detectable |
| Repetición | 6x por segundo | Redundancia para robustez |

### Estructura del Mensaje (por segundo)

```
┌──────────────────────────────────────────────────────────────────┐
│ 1 SEGUNDO = 1000 bits disponibles                                │
├──────────────────────────────────────────────────────────────────┤
│                                                                  │
│ ┌─────────┬───────────┬───────────┬──────────────┬─────────┐    │
│ │  SYNC   │ CLIENT_ID │ TIMESTAMP │   PAYLOAD    │   CRC   │    │
│ │ 32 bits │  32 bits  │  32 bits  │  ~40 bits    │ 16 bits │    │
│ └─────────┴───────────┴───────────┴──────────────┴─────────┘    │
│                                                                  │
│ Total por frame: ~152 bits                                       │
│ Repeticiones por segundo: 6 (para redundancia)                   │
│                                                                  │
└──────────────────────────────────────────────────────────────────┘
```

### Campos del Mensaje

| Campo | Bits | Descripción |
|-------|------|-------------|
| SYNC | 32 | Patrón fijo `0xAC0571CA` ("ACUSTICA" en hex) para sincronización |
| CLIENT_ID | 32 | ID único del cliente (hasta 4 mil millones de clientes) |
| TIMESTAMP | 32 | Segundos desde epoch (identifica momento de grabación) |
| PAYLOAD | ~40 | Datos adicionales (número de serie equipo, etc.) |
| CRC-16 | 16 | Verificación de integridad |

### Cálculos de Señal

```
Frecuencia de muestreo: 192,000 Hz
Frecuencia portadora:    21,000 Hz
Período de portadora:    192000 / 21000 ≈ 9.14 samples

Samples por bit:         192 (1 ms a 192kHz)
Ciclos de 21kHz por bit: 21 ciclos

Nivel de watermark:      -50 dB = 0.00316 × amplitud máxima
En 24-bit MSB-aligned:   0x00051EB8 (aproximadamente)
```

---

## BLOQUE 1: PROTOTIPO FUNCIONAL ✅ COMPLETADO

**Objetivo:** Demostrar viabilidad técnica con implementación mínima
**Estado:** Completado exitosamente el 2025-01-05

### 1.1 Preparación del Entorno
- [x] Crear rama `feature/ultrasonic-watermark`
- [x] Crear configuración de build `2AMi4o8xxxxxx_hydro_wm`
- [x] Definir flag `-DWATERMARK_ENABLED=1`

### 1.2 Generación de Portadora Ultrasónica
- [x] Crear tabla de seno para 21kHz (precalculada)
- [x] Implementar generador de fase en `UserBufferManagement()`
- [x] Verificar que genera tono limpio de 21kHz (21,070 Hz verificado en espectrograma)

**Código conceptual:**
```c
// Tabla de seno para 21kHz @ 192kHz (9.14 samples por ciclo)
// Usamos 256 entradas con interpolación
static const int sine_table[256] = { /* valores precalculados */ };

// Fase acumulada (mantiene continuidad entre llamadas)
static unsigned phase_accumulator = 0;

// Incremento de fase por sample para 21kHz
// phase_increment = (21000 / 192000) * 2^32 ≈ 469,762,048
#define PHASE_INCREMENT 469762048
```

### 1.3 Modulación OOK Simple
- [x] Implementar buffer circular para mensaje
- [x] Contador de samples para timing de bits
- [x] Lógica on/off basada en bit actual

**Flujo:**
```
Cada sample:
  1. Obtener bit actual del mensaje (según posición temporal)
  2. Si bit == 1: generar sample de seno a 21kHz
  3. Si bit == 0: generar silencio (o nivel muy bajo)
  4. Escalar a -50dB
  5. Sumar al audio diferencial
```

### 1.4 Integración con Procesamiento Diferencial
- [x] Modificar `UserBufferManagement()` para agregar watermark
- [x] Aplicar a los 4 canales diferenciales
- [x] Verificar que no introduce clipping (usa saturación)

**Pseudocódigo:**
```c
void UserBufferManagement(unsigned sampsFromUsbToAudio[], unsigned sampsFromAudioToUsb[])
{
    // ... código diferencial existente ...

    // Generar sample de watermark
    int watermark_sample = generate_watermark_sample();

    // Agregar a cada canal diferencial
    diff0 = saturate_24bit_msb((long long)diff0 + watermark_sample);
    diff1 = saturate_24bit_msb((long long)diff1 + watermark_sample);
    diff2 = saturate_24bit_msb((long long)diff2 + watermark_sample);
    diff3 = saturate_24bit_msb((long long)diff3 + watermark_sample);

    // ... resto del código ...
}
```

### 1.5 Mensaje Hardcoded para Pruebas
- [x] Definir mensaje fijo: SYNC + "MARINA" + CRC
- [x] Implementar repetición continua
- [x] Verificar timing correcto (1000 bps)

### 1.6 Compilación y Prueba Básica
- [x] Compilar firmware con watermark (3.0MB generado)
- [x] Flashear a la placa (versión _hydro_wm)
- [x] Grabar audio de prueba (test_watermark.wav 8.32s @ 192kHz)
- [x] Verificar en espectrograma que aparece tono a 21kHz (21,070 Hz @ -16.5dB)

### 1.7 Decoder Básico (Python)
- [x] Script Python para leer archivo WAV (`decoder_watermark.py`)
- [x] Filtro pasa-banda centrado en 21kHz
- [x] Detector de envolvente
- [x] Decodificación de bits
- [x] Verificación de SYNC y CRC
- [x] **MEJORADO:** Muestreo del centro del bit (50%) para evitar transiciones OOK
- [x] **MEJORADO:** Threshold híbrido (Otsu + Mean) / 2 para robustez
- [x] **PROBADO:** 98.5% confianza, 64/65 mensajes válidos, CRC verificado

**Estructura del decoder:**
```python
# decoder_prototype.py
import numpy as np
from scipy import signal
from scipy.io import wavfile

def decode_watermark(wav_file):
    # 1. Leer archivo
    rate, data = wavfile.read(wav_file)

    # 2. Filtro pasa-banda 20.5-21.5 kHz
    sos = signal.butter(4, [20500, 21500], btype='band', fs=rate, output='sos')
    filtered = signal.sosfilt(sos, data)

    # 3. Detector de envolvente (rectificación + LPF)
    envelope = np.abs(signal.hilbert(filtered))

    # 4. Muestrear a 1000 Hz (1 bit/ms)
    samples_per_bit = rate // 1000
    bits = []
    for i in range(0, len(envelope), samples_per_bit):
        chunk = envelope[i:i+samples_per_bit]
        bit = 1 if np.mean(chunk) > threshold else 0
        bits.append(bit)

    # 5. Buscar patrón SYNC
    sync_pattern = [...]  # 0xAC0571CA en bits
    # ... correlación y extracción ...

    return decoded_message
```

---

## BLOQUE 2: PREGUNTAS PARA EL JEFE (Pre-Producción)

Antes de avanzar a producción, necesitamos clarificar estos puntos:

### 2.1 Sobre Robustez

| # | Pregunta | Opciones | Impacto |
|---|----------|----------|---------|
| 1 | ¿La firma debe sobrevivir compresión MP3? | Sí / No | Si sí, necesitamos técnica más robusta |
| 2 | ¿La firma debe sobrevivir conversión a otro sample rate? | Sí / No | Afecta frecuencia de portadora |
| 3 | ¿La firma debe sobrevivir re-grabación analógica? | Sí / No | Requiere redundancia extrema |
| 4 | ¿Qué nivel de manipulación maliciosa esperamos? | Bajo/Medio/Alto | Define complejidad del sistema |

### 2.2 Sobre Contenido del Mensaje

| # | Pregunta | Opciones | Impacto |
|---|----------|----------|---------|
| 5 | ¿Qué datos debe contener la firma? | ID cliente / Timestamp / Ubicación / Equipo | Define tamaño del mensaje |
| 6 | ¿El CLIENT_ID es por empresa o por equipo? | Empresa / Equipo / Grabación | Define granularidad |
| 7 | ¿Se necesita timestamp en la firma? | Sí / No | Añade 32 bits, requiere RTC |
| 8 | ¿Texto legible ("ACUSTICA MARINA") o solo ID numérico? | Texto / ID | Texto usa más bits |

### 2.3 Sobre el Decoder

| # | Pregunta | Opciones | Impacto |
|---|----------|----------|---------|
| 9 | ¿El decoder es software para PC? | Sí / No | Más fácil de implementar |
| 10 | ¿El decoder requiere clave secreta? | Sí / No | Añade capa de seguridad |
| 11 | ¿El cliente recibe el decoder? | Sí / No | Si sí, no puede ser secreto |
| 12 | ¿Acústica Marina verifica centralmente? | Sí / No | Modelo de negocio diferente |

### 2.4 Sobre Seguridad

| # | Pregunta | Opciones | Impacto |
|---|----------|----------|---------|
| 13 | ¿La firma debe ser criptográficamente segura? | Sí / No | Añade complejidad significativa |
| 14 | ¿Preocupa que alguien "clone" la firma? | Sí / No | Requiere firma digital real |
| 15 | ¿El algoritmo debe ser secreto? | Sí / No | Security by obscurity vs. crypto |

### 2.5 Sobre Producción

| # | Pregunta | Opciones | Impacto |
|---|----------|----------|---------|
| 16 | ¿Frecuencia de muestreo de producción? | 48k / 96k / 192k | Afecta rango ultrasónico |
| 17 | ¿Todos los canales llevan la firma o solo uno? | Todos / Uno | Balance redundancia vs overhead |
| 18 | ¿La firma debe poder desactivarse? | Sí / No | Flexibilidad de producto |

---

## BLOQUE 3: ROADMAP POST-PROTOTIPO (Esquema)

*Este bloque se completará después de las respuestas del Bloque 2*

### 3.1 Mejoras de Robustez (si se requiere)
- [ ] Implementar spread spectrum verdadero (DSSS)
- [ ] Agregar códigos de corrección de errores (Reed-Solomon)
- [ ] Implementar redundancia multi-frecuencia
- [ ] Pruebas de robustez contra MP3, AAC, Opus

### 3.2 Seguridad Criptográfica (si se requiere)
- [ ] Implementar HMAC para autenticación
- [ ] Sistema de claves por cliente
- [ ] Rotación de claves
- [ ] Prevención de replay attacks

### 3.3 Gestión de Clientes
- [ ] Sistema de provisioning de CLIENT_ID
- [ ] Base de datos de clientes y claves
- [ ] Portal web para verificación (opcional)

### 3.4 Decoder de Producción
- [ ] Aplicación desktop (Python/Electron)
- [ ] Interfaz gráfica amigable
- [ ] Reporte de verificación PDF
- [ ] Batch processing de múltiples archivos

### 3.5 Documentación y Entrega
- [ ] Manual técnico del sistema
- [ ] Guía de usuario para decoder
- [ ] Especificación de formato de firma
- [ ] Procedimientos de verificación

---

## BLOQUE 4: CONSIDERACIONES TÉCNICAS IMPORTANTES

### 4.1 Frecuencia de Muestreo y Rango Ultrasónico

| Sample Rate | Nyquist | Rango Ultrasónico Disponible | Portadora Recomendada |
|-------------|---------|------------------------------|----------------------|
| 44.1 kHz | 22.05 kHz | 20-22 kHz (muy limitado) | ⚠️ No recomendado |
| 48 kHz | 24 kHz | 20-24 kHz (limitado) | 21-22 kHz |
| 96 kHz | 48 kHz | 20-48 kHz (bueno) | 21-25 kHz |
| **192 kHz** | **96 kHz** | **20-96 kHz (excelente)** | **21 kHz** ✅ |

**Importante:** Si el cliente graba a 48kHz, la portadora de 21kHz todavía funciona pero queda muy cerca del límite audible. A 192kHz tenemos margen amplio.

### 4.2 Nivel del Watermark vs Calidad de Audio

| Nivel (dB) | Amplitud Relativa | Audibilidad | Detectabilidad |
|------------|-------------------|-------------|----------------|
| -40 dB | 1% | Posiblemente audible | Excelente |
| **-50 dB** | **0.3%** | **Imperceptible** | **Buena** ✅ |
| -60 dB | 0.1% | Imperceptible | Marginal |
| -70 dB | 0.03% | Imperceptible | Difícil |

**Recomendación:** Comenzar con -50dB y ajustar según pruebas.

### 4.3 Recursos del XU316

| Recurso | Disponible | Uso Estimado Watermark | Margen |
|---------|------------|------------------------|--------|
| CPU por sample | ~3000 ciclos | ~100-200 ciclos | ✅ Amplio |
| RAM | 512 KB/tile | ~1-2 KB (tablas + buffers) | ✅ Amplio |
| Timers | 10 por tile | 0 (usa contador de samples) | ✅ N/A |

**Conclusión:** El XU316 tiene recursos de sobra para implementar watermarking en tiempo real.

---

## BLOQUE 5: RIESGOS Y MITIGACIONES

| Riesgo | Probabilidad | Impacto | Mitigación |
|--------|--------------|---------|------------|
| Watermark audible | Media | Alto | Ajustar nivel, pruebas de escucha |
| Detector no funciona | Media | Alto | Redundancia, pruebas exhaustivas |
| Compresión destruye marca | Alta (si usan MP3) | Alto | Técnicas más robustas en v2 |
| Manipulación maliciosa | Baja | Medio | Spread spectrum, redundancia |
| Interferencia con datos científicos | Baja | Alto | Frecuencia bien fuera de rango de interés |

---

## Cronograma Estimado (Prototipo)

| Fase | Duración Estimada | Entregable |
|------|-------------------|------------|
| Bloque 1.1-1.2 | 1-2 días | Generador de tono 21kHz funcionando |
| Bloque 1.3-1.4 | 2-3 días | Modulación integrada con audio |
| Bloque 1.5-1.6 | 1 día | Firmware completo compilado y flasheado |
| Bloque 1.7 | 2-3 días | Decoder Python funcional |
| **Total Prototipo** | **~1-2 semanas** | Demo funcional end-to-end |

---

## Próximos Pasos Inmediatos

1. **Revisar este roadmap con el jefe**
2. **Obtener respuestas a preguntas del Bloque 2**
3. **Comenzar implementación del Bloque 1**
4. **Iterar según feedback**

---

## Referencias Técnicas

- [Amazon Audio Watermarking Algorithm](https://www.amazon.science/blog/audio-watermarking-algorithm-is-first-to-solve-second-screen-problem-in-real-time)
- [Fraunhofer Audio Watermarking](https://www.sit.fraunhofer.de/en/offers/projekte/digital-watermarking/audio-watermarking/)
- [Digimarc Next-Gen Audio Watermarking (2025)](https://www.digimarc.com/press-releases/2025/07/16/digimarc-revolutionizes-audio-content-authentication-protection-next)
- [Chirp Data-over-Sound (ARM Cortex)](https://armkeil.blob.core.windows.net/developer/Files/pdf/white-paper/chirp-arm-data-over-sound.pdf)
- [Psychoacoustic Audio Watermarking](https://www.scoredetect.com/blog/posts/psychoacoustic-audio-watermarking-how-it-works)

