// Copyright 2024-2025 Acustica Marina SpA / XMOS LIMITED.
// Ultrasonic Audio Watermarking for Hydrophone Recordings
//
// This module embeds an inaudible digital signature in audio streams using
// a 21kHz ultrasonic carrier with OOK (On-Off Keying) modulation.
//
// Technical specifications:
//   - Carrier frequency: 21,000 Hz (ultrasonic, inaudible to humans)
//   - Modulation: OOK (On-Off Keying)
//   - Bit rate: 1,000 bps (1 bit per millisecond)
//   - Watermark level: -50 dB relative to full scale
//   - Message format: [SYNC 32b][CLIENT_ID 32b][PAYLOAD 48b][CRC 16b] = 128 bits
//   - Repetition: ~7.8 times per second for redundancy

#ifndef WATERMARK_ULTRASONIC_H
#define WATERMARK_ULTRASONIC_H

#include <stdint.h>

// Carrier frequency in Hz
#define WM_CARRIER_FREQ         21000

// Bit rate in bits per second
#define WM_BIT_RATE             1000

// Watermark level relative to full scale
// -50 dB = 10^(-50/20) = 0.00316 ≈ 1/316
#define WM_LEVEL_DIVISOR        316

// Soft OOK envelope shaping parameters
// This smooths the on/off transitions to reduce spectral sidebands
// RAMP_PERCENT: percentage of bit period used for fade in/out (10-20% recommended)
#define WM_RAMP_PERCENT         15
// ENVELOPE_MAX: maximum envelope value (use power of 2 for efficient division)
#define WM_ENVELOPE_MAX         256

// Sync pattern for message detection (hex representation of "ACUS")
#define WM_SYNC_PATTERN         0xAC0571CA

// Sine table size (must be power of 2)
#define WM_SINE_TABLE_SIZE      256
#define WM_SINE_TABLE_MASK      (WM_SINE_TABLE_SIZE - 1)

// Message structure sizes (in bits)
#define WM_SYNC_BITS            32
#define WM_CLIENT_ID_BITS       32
#define WM_PAYLOAD_BITS         48
#define WM_CRC_BITS             16
#define WM_TOTAL_BITS           (WM_SYNC_BITS + WM_CLIENT_ID_BITS + WM_PAYLOAD_BITS + WM_CRC_BITS)

// Initialize the watermark generator
// Must be called once at startup or when sample rate changes
// @param sample_freq: Sample frequency in Hz (e.g., 192000)
void watermark_init(unsigned sample_freq);

// Generate one sample of watermark signal
// Called once per audio sample (at sample rate frequency)
// @return: Watermark sample value (24-bit MSB-aligned in 32-bit container)
//          Already scaled to appropriate level (-50dB)
int watermark_get_sample(void);

// Set the client ID for the watermark
// @param client_id: 32-bit unique client identifier
void watermark_set_client_id(unsigned client_id);

// Set custom payload data
// @param payload: 6 bytes of custom data (48 bits)
void watermark_set_payload(const unsigned char payload[6]);

#endif // WATERMARK_ULTRASONIC_H
