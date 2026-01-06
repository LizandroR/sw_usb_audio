// Copyright 2024-2025 Acustica Marina SpA / XMOS LIMITED.
// Ultrasonic Audio Watermarking Implementation
//
// Generates a 21kHz ultrasonic carrier modulated with OOK to embed
// digital signatures in hydrophone audio recordings.

#include <stdint.h>
#include "watermark_ultrasonic.h"

// Pre-calculated sine table (256 entries)
// Values are 24-bit signed, MSB-aligned in 32-bit
// Generated with: sin(2*pi*i/256) * 0x7FFFFF00
static const int sine_table[WM_SINE_TABLE_SIZE] = {
    0x00000000, 0x03242AB8, 0x0647D96F, 0x096A9036, 0x0C8BD344, 0x0FAB270B, 0x12C81048, 0x15E21418,
    0x18F8B80A, 0x1C0B8232, 0x1F19F93C, 0x2223A481, 0x25280C13, 0x2826B8D7, 0x2B1F3495, 0x2E110A05,
    0x30FBC4EB, 0x33DEF21F, 0x36BA1FA6, 0x398CDCBF, 0x3C56B9F7, 0x3F174939, 0x41CE1DE0, 0x447ACCC7,
    0x471CEC58, 0x49B414A0, 0x4C3FDF5B, 0x4EBFE807, 0x5133CBF1, 0x539B2A48, 0x55F5A426, 0x5842DCA3,
    0x5A8278E4, 0x5CB42026, 0x5ED77BCB, 0x60EC376E, 0x62F200E6, 0x64E8885C, 0x66CF8052, 0x68A69DAF,
    0x6A6D97CF, 0x6C242888, 0x6DCA0C38, 0x6F5F01D3, 0x70E2CAE4, 0x72552BA0, 0x73B5EAE9, 0x7504D25B,
    0x7641AE50, 0x776C4DEC, 0x78848322, 0x798A22BE, 0x7A7D0466, 0x7B5D02A6, 0x7C29FAF5, 0x7CE3CDB7,
    0x7D8A5E44, 0x7E1D92ED, 0x7E9D54FE, 0x7F0990C5, 0x7F623590, 0x7FA735B4, 0x7FD8868E, 0x7FF62082,
    0x7FFFFF00, 0x7FF62082, 0x7FD8868E, 0x7FA735B4, 0x7F623590, 0x7F0990C5, 0x7E9D54FE, 0x7E1D92ED,
    0x7D8A5E44, 0x7CE3CDB7, 0x7C29FAF5, 0x7B5D02A6, 0x7A7D0466, 0x798A22BE, 0x78848322, 0x776C4DEC,
    0x7641AE50, 0x7504D25B, 0x73B5EAE9, 0x72552BA0, 0x70E2CAE4, 0x6F5F01D3, 0x6DCA0C38, 0x6C242888,
    0x6A6D97CF, 0x68A69DAF, 0x66CF8052, 0x64E8885C, 0x62F200E6, 0x60EC376E, 0x5ED77BCB, 0x5CB42026,
    0x5A8278E4, 0x5842DCA3, 0x55F5A426, 0x539B2A48, 0x5133CBF1, 0x4EBFE807, 0x4C3FDF5B, 0x49B414A0,
    0x471CEC58, 0x447ACCC7, 0x41CE1DE0, 0x3F174939, 0x3C56B9F7, 0x398CDCBF, 0x36BA1FA6, 0x33DEF21F,
    0x30FBC4EB, 0x2E110A05, 0x2B1F3495, 0x2826B8D7, 0x25280C13, 0x2223A481, 0x1F19F93C, 0x1C0B8232,
    0x18F8B80A, 0x15E21418, 0x12C81048, 0x0FAB270B, 0x0C8BD344, 0x096A9036, 0x0647D96F, 0x03242AB8,
    0x00000000, 0xFCDBD548, 0xF9B82691, 0xF6956FCA, 0xF3742CBC, 0xF054D8F5, 0xED37EFB8, 0xEA1DEBE8,
    0xE70747F6, 0xE3F47DCE, 0xE0E606C4, 0xDDDC5B7F, 0xDAD7F3ED, 0xD7D94729, 0xD4E0CB6B, 0xD1EEF5FB,
    0xCF043B15, 0xCC210DE1, 0xC945E05A, 0xC6732341, 0xC3A94609, 0xC0E8B6C7, 0xBE31E220, 0xBB853339,
    0xB8E313A8, 0xB64BEB60, 0xB3C020A5, 0xB14017F9, 0xAECC340F, 0xAC64D5B8, 0xAA0A5BDA, 0xA7BD235D,
    0xA57D871C, 0xA34BDFDA, 0xA1288435, 0x9F13C892, 0x9D0DFF1A, 0x9B1777A4, 0x99307FAE, 0x97596251,
    0x95926831, 0x93DBD778, 0x9235F3C8, 0x90A0FE2D, 0x8F1D351C, 0x8DAAD460, 0x8C4A1517, 0x8AFB2DA5,
    0x89BE51B0, 0x8893B214, 0x877B7CDE, 0x8675DD42, 0x8582FB9A, 0x84A2FD5A, 0x83D6050B, 0x831C3249,
    0x8275A1BC, 0x81E26D13, 0x8162AB02, 0x80F66F3B, 0x809DCA70, 0x8058CA4C, 0x80277972, 0x8009DF7E,
    0x80000100, 0x8009DF7E, 0x80277972, 0x8058CA4C, 0x809DCA70, 0x80F66F3B, 0x8162AB02, 0x81E26D13,
    0x8275A1BC, 0x831C3249, 0x83D6050B, 0x84A2FD5A, 0x8582FB9A, 0x8675DD42, 0x877B7CDE, 0x8893B214,
    0x89BE51B0, 0x8AFB2DA5, 0x8C4A1517, 0x8DAAD460, 0x8F1D351C, 0x90A0FE2D, 0x9235F3C8, 0x93DBD778,
    0x95926831, 0x97596251, 0x99307FAE, 0x9B1777A4, 0x9D0DFF1A, 0x9F13C892, 0xA1288435, 0xA34BDFDA,
    0xA57D871C, 0xA7BD235D, 0xAA0A5BDA, 0xAC64D5B8, 0xAECC340F, 0xB14017F9, 0xB3C020A5, 0xB64BEB60,
    0xB8E313A8, 0xBB853339, 0xBE31E220, 0xC0E8B6C7, 0xC3A94609, 0xC6732341, 0xC945E05A, 0xCC210DE1,
    0xCF043B15, 0xD1EEF5FB, 0xD4E0CB6B, 0xD7D94729, 0xDAD7F3ED, 0xDDDC5B7F, 0xE0E606C4, 0xE3F47DCE,
    0xE70747F6, 0xEA1DEBE8, 0xED37EFB8, 0xF054D8F5, 0xF3742CBC, 0xF6956FCA, 0xF9B82691, 0xFCDBD548
};

// Phase accumulator for carrier generation
static unsigned phase_accumulator = 0;
static unsigned phase_increment = 28;  // Default for 192kHz (fallback if init not called)

// Debug: flag to know if init was called
static int init_called = 0;

// Bit timing
static unsigned samples_per_bit = 192;  // Default for 192kHz @ 1000bps
static unsigned sample_counter = 0;

// Soft OOK envelope shaping state
// envelope_current smoothly transitions between 0 and WM_ENVELOPE_MAX
// This eliminates abrupt on/off transitions that cause spectral sidebands
static int envelope_current = 0;        // Current envelope value (0 to WM_ENVELOPE_MAX)
static unsigned envelope_ramp_rate = 9; // Increment per sample (calculated in init)

// Message state
static unsigned bit_index = 0;
// Pre-initialized message buffer with SYNC + default CLIENT_ID + PAYLOAD + CRC
// This ensures watermark works even if init() is not called
// SYNC=0xAC0571CA, CLIENT_ID=0x00000001, PAYLOAD="MARINA", CRC=calculated
static unsigned message_buffer[4] = {0xAC0571CA, 0x00000001, 0x4D415249, 0x4E41B5D3};
static unsigned message_length_bits = WM_TOTAL_BITS;

// Client ID and payload
static unsigned client_id = 0x00000001;  // Default client ID
static unsigned char payload[6] = {'M', 'A', 'R', 'I', 'N', 'A'};  // Default payload

// CRC-16 lookup table (CRC-16-CCITT)
static const unsigned short crc16_table[256] = {
    0x0000, 0x1021, 0x2042, 0x3063, 0x4084, 0x50A5, 0x60C6, 0x70E7,
    0x8108, 0x9129, 0xA14A, 0xB16B, 0xC18C, 0xD1AD, 0xE1CE, 0xF1EF,
    0x1231, 0x0210, 0x3273, 0x2252, 0x52B5, 0x4294, 0x72F7, 0x62D6,
    0x9339, 0x8318, 0xB37B, 0xA35A, 0xD3BD, 0xC39C, 0xF3FF, 0xE3DE,
    0x2462, 0x3443, 0x0420, 0x1401, 0x64E6, 0x74C7, 0x44A4, 0x5485,
    0xA56A, 0xB54B, 0x8528, 0x9509, 0xE5EE, 0xF5CF, 0xC5AC, 0xD58D,
    0x3653, 0x2672, 0x1611, 0x0630, 0x76D7, 0x66F6, 0x5695, 0x46B4,
    0xB75B, 0xA77A, 0x9719, 0x8738, 0xF7DF, 0xE7FE, 0xD79D, 0xC7BC,
    0x48C4, 0x58E5, 0x6886, 0x78A7, 0x0840, 0x1861, 0x2802, 0x3823,
    0xC9CC, 0xD9ED, 0xE98E, 0xF9AF, 0x8948, 0x9969, 0xA90A, 0xB92B,
    0x5AF5, 0x4AD4, 0x7AB7, 0x6A96, 0x1A71, 0x0A50, 0x3A33, 0x2A12,
    0xDBFD, 0xCBDC, 0xFBBF, 0xEB9E, 0x9B79, 0x8B58, 0xBB3B, 0xAB1A,
    0x6CA6, 0x7C87, 0x4CE4, 0x5CC5, 0x2C22, 0x3C03, 0x0C60, 0x1C41,
    0xEDAE, 0xFD8F, 0xCDEC, 0xDDCD, 0xAD2A, 0xBD0B, 0x8D68, 0x9D49,
    0x7E97, 0x6EB6, 0x5ED5, 0x4EF4, 0x3E13, 0x2E32, 0x1E51, 0x0E70,
    0xFF9F, 0xEFBE, 0xDFDD, 0xCFFC, 0xBF1B, 0xAF3A, 0x9F59, 0x8F78,
    0x9188, 0x81A9, 0xB1CA, 0xA1EB, 0xD10C, 0xC12D, 0xF14E, 0xE16F,
    0x1080, 0x00A1, 0x30C2, 0x20E3, 0x5004, 0x4025, 0x7046, 0x6067,
    0x83B9, 0x9398, 0xA3FB, 0xB3DA, 0xC33D, 0xD31C, 0xE37F, 0xF35E,
    0x02B1, 0x1290, 0x22F3, 0x32D2, 0x4235, 0x5214, 0x6277, 0x7256,
    0xB5EA, 0xA5CB, 0x95A8, 0x8589, 0xF56E, 0xE54F, 0xD52C, 0xC50D,
    0x34E2, 0x24C3, 0x14A0, 0x0481, 0x7466, 0x6447, 0x5424, 0x4405,
    0xA7DB, 0xB7FA, 0x8799, 0x97B8, 0xE75F, 0xF77E, 0xC71D, 0xD73C,
    0x26D3, 0x36F2, 0x0691, 0x16B0, 0x6657, 0x7676, 0x4615, 0x5634,
    0xD94C, 0xC96D, 0xF90E, 0xE92F, 0x99C8, 0x89E9, 0xB98A, 0xA9AB,
    0x5844, 0x4865, 0x7806, 0x6827, 0x18C0, 0x08E1, 0x3882, 0x28A3,
    0xCB7D, 0xDB5C, 0xEB3F, 0xFB1E, 0x8BF9, 0x9BD8, 0xABBB, 0xBB9A,
    0x4A75, 0x5A54, 0x6A37, 0x7A16, 0x0AF1, 0x1AD0, 0x2AB3, 0x3A92,
    0xFD2E, 0xED0F, 0xDD6C, 0xCD4D, 0xBDAA, 0xAD8B, 0x9DE8, 0x8DC9,
    0x7C26, 0x6C07, 0x5C64, 0x4C45, 0x3CA2, 0x2C83, 0x1CE0, 0x0CC1,
    0xEF1F, 0xFF3E, 0xCF5D, 0xDF7C, 0xAF9B, 0xBFBA, 0x8FD9, 0x9FF8,
    0x6E17, 0x7E36, 0x4E55, 0x5E74, 0x2E93, 0x3EB2, 0x0ED1, 0x1EF0
};

// Calculate CRC-16 for the message
static unsigned short calculate_crc16(unsigned char *data, unsigned length)
{
    unsigned short crc = 0xFFFF;
    for (unsigned i = 0; i < length; i++)
    {
        unsigned char idx = ((crc >> 8) ^ data[i]) & 0xFF;
        crc = (crc << 8) ^ crc16_table[idx];
    }
    return crc;
}

// Build the complete message with SYNC, CLIENT_ID, PAYLOAD, and CRC
static void build_message(void)
{
    unsigned char msg_bytes[14];  // 112 bits = 14 bytes (before CRC)

    // SYNC pattern (4 bytes)
    msg_bytes[0] = (WM_SYNC_PATTERN >> 24) & 0xFF;
    msg_bytes[1] = (WM_SYNC_PATTERN >> 16) & 0xFF;
    msg_bytes[2] = (WM_SYNC_PATTERN >> 8) & 0xFF;
    msg_bytes[3] = WM_SYNC_PATTERN & 0xFF;

    // CLIENT_ID (4 bytes)
    msg_bytes[4] = (client_id >> 24) & 0xFF;
    msg_bytes[5] = (client_id >> 16) & 0xFF;
    msg_bytes[6] = (client_id >> 8) & 0xFF;
    msg_bytes[7] = client_id & 0xFF;

    // PAYLOAD (6 bytes)
    for (int i = 0; i < 6; i++)
    {
        msg_bytes[8 + i] = payload[i];
    }

    // Calculate CRC-16 over SYNC + CLIENT_ID + PAYLOAD (14 bytes)
    unsigned short crc = calculate_crc16(msg_bytes, 14);

    // Pack into 32-bit words (16 bytes total = 128 bits = 4 words)
    message_buffer[0] = ((unsigned)msg_bytes[0] << 24) | ((unsigned)msg_bytes[1] << 16) |
                        ((unsigned)msg_bytes[2] << 8) | (unsigned)msg_bytes[3];
    message_buffer[1] = ((unsigned)msg_bytes[4] << 24) | ((unsigned)msg_bytes[5] << 16) |
                        ((unsigned)msg_bytes[6] << 8) | (unsigned)msg_bytes[7];
    message_buffer[2] = ((unsigned)msg_bytes[8] << 24) | ((unsigned)msg_bytes[9] << 16) |
                        ((unsigned)msg_bytes[10] << 8) | (unsigned)msg_bytes[11];
    message_buffer[3] = ((unsigned)msg_bytes[12] << 24) | ((unsigned)msg_bytes[13] << 16) |
                        ((unsigned)(crc >> 8) << 8) | (unsigned)(crc & 0xFF);
}

// Get current bit from message buffer
static inline int get_current_bit(void)
{
    unsigned word_index = bit_index >> 5;  // bit_index / 32
    unsigned bit_in_word = 31 - (bit_index & 0x1F);  // MSB first
    return (message_buffer[word_index] >> bit_in_word) & 1;
}

void watermark_init(unsigned sample_freq)
{
    init_called = 1;

    // Protect against division by zero
    if (sample_freq == 0)
    {
        sample_freq = 192000;  // Default to 192kHz
    }

    // Calculate phase increment for carrier frequency
    // phase_increment = (carrier_freq / sample_freq) * 256 (table size)
    // We use fixed-point: phase_increment = (carrier_freq * 256) / sample_freq
    phase_increment = (WM_CARRIER_FREQ * WM_SINE_TABLE_SIZE) / sample_freq;

    // Samples per bit = sample_freq / bit_rate
    samples_per_bit = sample_freq / WM_BIT_RATE;

    // Calculate envelope ramp rate for soft OOK
    // ramp_samples = samples_per_bit * WM_RAMP_PERCENT / 100
    // ramp_rate = WM_ENVELOPE_MAX / ramp_samples
    unsigned ramp_samples = (samples_per_bit * WM_RAMP_PERCENT) / 100;
    if (ramp_samples < 1) ramp_samples = 1;  // Prevent division by zero
    envelope_ramp_rate = WM_ENVELOPE_MAX / ramp_samples;
    if (envelope_ramp_rate < 1) envelope_ramp_rate = 1;  // Ensure minimum rate

    // Reset state
    phase_accumulator = 0;
    sample_counter = 0;
    bit_index = 0;
    envelope_current = 0;

    // Build initial message
    build_message();
}

void watermark_set_client_id(unsigned new_client_id)
{
    client_id = new_client_id;
    build_message();  // Rebuild with new ID
}

void watermark_set_payload(const unsigned char new_payload[6])
{
    for (int i = 0; i < 6; i++)
    {
        payload[i] = new_payload[i];
    }
    build_message();  // Rebuild with new payload
}

int watermark_get_sample(void)
{
    // Get current bit value
    int current_bit = get_current_bit();

    // Get sine sample from table
    unsigned table_index = phase_accumulator & WM_SINE_TABLE_MASK;
    int sine_sample = sine_table[table_index];

    // Advance phase
    phase_accumulator += phase_increment;

    // Advance bit timing
    sample_counter++;
    if (sample_counter >= samples_per_bit)
    {
        sample_counter = 0;
        bit_index++;
        if (bit_index >= message_length_bits)
        {
            bit_index = 0;  // Loop message
        }
    }

    // Soft OOK: smoothly transition envelope towards target
    // This reduces spectral sidebands caused by abrupt on/off switching
    int envelope_target = current_bit ? WM_ENVELOPE_MAX : 0;

    if (envelope_current < envelope_target)
    {
        // Ramping up
        envelope_current += envelope_ramp_rate;
        if (envelope_current > envelope_target)
        {
            envelope_current = envelope_target;
        }
    }
    else if (envelope_current > envelope_target)
    {
        // Ramping down
        envelope_current -= envelope_ramp_rate;
        if (envelope_current < envelope_target)
        {
            envelope_current = envelope_target;
        }
    }

    // Apply envelope and level scaling
    // Output = (sine * envelope / ENVELOPE_MAX) / LEVEL_DIVISOR
    // Reordered to prevent overflow: (sine / LEVEL_DIVISOR) * envelope / ENVELOPE_MAX
    int scaled_sine = sine_sample / WM_LEVEL_DIVISOR;
    return (scaled_sine * envelope_current) / WM_ENVELOPE_MAX;
}
