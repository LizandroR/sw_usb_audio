#!/usr/bin/env python3
"""
Ultrasonic Watermark Decoder - Prototype v0.1
For Acustica Marina SpA - Hydrophone Audio Authentication

This script decodes ultrasonic watermarks embedded in audio files by the
XK-AUDIO-316-MC-AB board running the hydro_wm firmware configuration.

Technical specifications:
    - Carrier frequency: 21,000 Hz
    - Modulation: OOK (On-Off Keying)
    - Bit rate: 1,000 bps (1 bit per millisecond)
    - Message format: [SYNC 32b][CLIENT_ID 32b][PAYLOAD 48b][CRC 16b]

Usage:
    python decoder_watermark.py <audio_file.wav>
    python decoder_watermark.py <audio_file.wav> --plot
    python decoder_watermark.py <audio_file.wav> --verbose

Requirements:
    pip install numpy scipy matplotlib

Author: Acustica Marina SpA / XMOS Development Team
Date: December 2024
"""

import numpy as np
from scipy import signal
from scipy.io import wavfile
import argparse
import sys
import struct

# Watermark parameters (must match firmware)
CARRIER_FREQ = 21000       # Hz
BIT_RATE = 1000            # bits per second
SYNC_PATTERN = 0xAC0571CA  # Sync pattern bytes
MESSAGE_BITS = 128         # Total message length in bits

# CRC-16-CCITT lookup table
CRC16_TABLE = [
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
]


def calculate_crc16(data_bytes):
    """Calculate CRC-16-CCITT checksum."""
    crc = 0xFFFF
    for byte in data_bytes:
        idx = ((crc >> 8) ^ byte) & 0xFF
        crc = ((crc << 8) ^ CRC16_TABLE[idx]) & 0xFFFF
    return crc


def bits_to_bytes(bits):
    """Convert a list of bits to bytes."""
    bytes_list = []
    for i in range(0, len(bits), 8):
        byte_bits = bits[i:i+8]
        if len(byte_bits) == 8:
            byte_val = 0
            for bit in byte_bits:
                byte_val = (byte_val << 1) | bit
            bytes_list.append(byte_val)
    return bytes(bytes_list)


def decode_watermark(wav_path, verbose=False, plot=False):
    """
    Decode ultrasonic watermark from a WAV file.

    Args:
        wav_path: Path to the WAV file
        verbose: Print detailed debug information
        plot: Show visualization plots

    Returns:
        dict with decoded information or None if not found
    """
    print(f"\n{'='*60}")
    print(f"  ACUSTICA MARINA - Ultrasonic Watermark Decoder v0.1")
    print(f"{'='*60}\n")

    # Read WAV file
    print(f"Reading: {wav_path}")
    try:
        sample_rate, audio = wavfile.read(wav_path)
    except Exception as e:
        print(f"Error reading file: {e}")
        return None

    # Handle stereo/multichannel - take first channel
    if len(audio.shape) > 1:
        audio = audio[:, 0]
        if verbose:
            print(f"  Multichannel audio detected, using first channel")

    # Normalize to float
    if audio.dtype == np.int16:
        audio = audio.astype(np.float64) / 32768.0
    elif audio.dtype == np.int32:
        audio = audio.astype(np.float64) / 2147483648.0
    else:
        audio = audio.astype(np.float64)

    duration = len(audio) / sample_rate
    print(f"  Sample rate: {sample_rate} Hz")
    print(f"  Duration: {duration:.2f} seconds")
    print(f"  Samples: {len(audio)}")

    # Check if sample rate supports our carrier frequency
    if sample_rate < CARRIER_FREQ * 2:
        print(f"\nWARNING: Sample rate too low for {CARRIER_FREQ} Hz carrier!")
        print(f"  Nyquist frequency: {sample_rate/2} Hz")
        return None

    # ════════════════════════════════════════════════════════════════
    # STEP 1: Bandpass filter around carrier frequency
    # ════════════════════════════════════════════════════════════════
    print(f"\nStep 1: Bandpass filtering around {CARRIER_FREQ} Hz...")

    bandwidth = 500  # Hz on each side
    low_freq = CARRIER_FREQ - bandwidth
    high_freq = CARRIER_FREQ + bandwidth

    # Design bandpass filter
    nyquist = sample_rate / 2
    low_norm = low_freq / nyquist
    high_norm = high_freq / nyquist

    # Ensure normalized frequencies are valid
    if high_norm >= 1.0:
        high_norm = 0.99
    if low_norm <= 0:
        low_norm = 0.01

    try:
        sos = signal.butter(6, [low_norm, high_norm], btype='band', output='sos')
        filtered = signal.sosfilt(sos, audio)
    except Exception as e:
        print(f"  Error in filtering: {e}")
        return None

    if verbose:
        print(f"  Filter: {low_freq}-{high_freq} Hz")
        print(f"  Filtered signal RMS: {np.sqrt(np.mean(filtered**2)):.6f}")

    # ════════════════════════════════════════════════════════════════
    # STEP 2: Envelope detection using Hilbert transform
    # ════════════════════════════════════════════════════════════════
    print("Step 2: Detecting envelope...")

    analytic = signal.hilbert(filtered)
    envelope = np.abs(analytic)

    # Low-pass filter the envelope to smooth it
    envelope_lpf_freq = BIT_RATE * 2  # Cutoff at 2x bit rate
    envelope_lpf_norm = envelope_lpf_freq / nyquist
    if envelope_lpf_norm >= 1.0:
        envelope_lpf_norm = 0.99

    sos_lpf = signal.butter(4, envelope_lpf_norm, btype='low', output='sos')
    envelope_smooth = signal.sosfilt(sos_lpf, envelope)

    if verbose:
        print(f"  Envelope max: {np.max(envelope_smooth):.6f}")
        print(f"  Envelope mean: {np.mean(envelope_smooth):.6f}")

    # ════════════════════════════════════════════════════════════════
    # STEP 3: Sample at bit rate to get bit values (IMPROVED)
    # ════════════════════════════════════════════════════════════════
    print("Step 3: Sampling at bit rate (center sampling)...")

    samples_per_bit = sample_rate // BIT_RATE
    num_bits = len(envelope_smooth) // samples_per_bit

    # IMPROVEMENT: Sample only the center 50% of each bit period
    # This avoids transition regions where OOK switches on/off
    center_window = samples_per_bit // 2  # 50% of bit period
    offset = samples_per_bit // 4  # Start at 25% into bit

    bit_values = []
    for i in range(num_bits):
        start = i * samples_per_bit + offset
        end = start + center_window
        if end <= len(envelope_smooth):
            chunk = envelope_smooth[start:end]
            bit_values.append(np.mean(chunk))

    bit_values = np.array(bit_values)

    if verbose:
        print(f"  Samples per bit: {samples_per_bit}")
        print(f"  Center window: {center_window} samples (50%)")
        print(f"  Total bits extracted: {len(bit_values)}")

    # ════════════════════════════════════════════════════════════════
    # STEP 4: Threshold to get binary bits (IMPROVED)
    # ════════════════════════════════════════════════════════════════
    print("Step 4: Thresholding (Otsu's method)...")

    # IMPROVEMENT: Use Otsu's method for optimal threshold
    # This finds the threshold that minimizes intra-class variance
    def otsu_threshold(values):
        """Calculate optimal threshold using Otsu's method."""
        hist, bin_edges = np.histogram(values, bins=256)
        bin_centers = (bin_edges[:-1] + bin_edges[1:]) / 2

        # Total weight
        weight_total = np.sum(hist)
        sum_total = np.sum(bin_centers * hist)

        sum_background = 0
        weight_background = 0
        max_variance = 0
        optimal_threshold = 0

        for i, (count, center) in enumerate(zip(hist, bin_centers)):
            weight_background += count
            if weight_background == 0:
                continue

            weight_foreground = weight_total - weight_background
            if weight_foreground == 0:
                break

            sum_background += center * count
            mean_background = sum_background / weight_background
            mean_foreground = (sum_total - sum_background) / weight_foreground

            variance_between = weight_background * weight_foreground * \
                              (mean_background - mean_foreground) ** 2

            if variance_between > max_variance:
                max_variance = variance_between
                optimal_threshold = center

        return optimal_threshold

    # Calculate threshold using multiple methods
    threshold_otsu = otsu_threshold(bit_values)
    threshold_mean = np.mean(bit_values)
    threshold_median = np.median(bit_values)

    # HYBRID APPROACH: Average of Otsu and Mean
    # This balances between the statistical optimal (Otsu) and
    # the signal-based estimate (Mean)
    threshold_hybrid = (threshold_otsu + threshold_mean) / 2

    # Use hybrid threshold
    threshold = threshold_hybrid
    method = "Hybrid(Otsu+Mean)/2"

    bits = (bit_values > threshold).astype(int)

    if verbose:
        print(f"  Threshold: {threshold:.6f} (method: {method})")
        print(f"  Otsu: {threshold_otsu:.6f}, Mean: {threshold_mean:.6f}, Median: {threshold_median:.6f}")
        print(f"  Ones: {np.sum(bits)}, Zeros: {len(bits) - np.sum(bits)}")

    # ════════════════════════════════════════════════════════════════
    # STEP 5: Find SYNC pattern using correlation
    # ════════════════════════════════════════════════════════════════
    print("Step 5: Searching for SYNC pattern...")

    # Convert SYNC pattern to bits
    sync_bytes = struct.pack('>I', SYNC_PATTERN)  # Big-endian
    sync_bits = np.unpackbits(np.frombuffer(sync_bytes, dtype=np.uint8))

    # Convert to bipolar for correlation
    bits_bipolar = bits.astype(float) * 2 - 1
    sync_bipolar = sync_bits.astype(float) * 2 - 1

    # Cross-correlation
    correlation = np.correlate(bits_bipolar, sync_bipolar, mode='valid')

    # Find peaks
    threshold_corr = len(sync_bits) * 0.75  # 75% match required
    sync_positions = np.where(correlation > threshold_corr)[0]

    if len(sync_positions) == 0:
        print("\n  No SYNC pattern found in audio!")
        print("  Possible causes:")
        print("    - Audio does not contain watermark")
        print("    - Watermark level too low")
        print("    - Audio was heavily processed/compressed")

        if plot:
            try:
                import matplotlib.pyplot as plt
                fig, axes = plt.subplots(4, 1, figsize=(12, 10))

                # Original audio
                time = np.arange(len(audio)) / sample_rate
                axes[0].plot(time[:sample_rate], audio[:sample_rate])
                axes[0].set_title('Original Audio (first second)')
                axes[0].set_xlabel('Time (s)')

                # Filtered signal
                axes[1].plot(time[:sample_rate], filtered[:sample_rate])
                axes[1].set_title(f'Bandpass Filtered ({low_freq}-{high_freq} Hz)')
                axes[1].set_xlabel('Time (s)')

                # Envelope
                axes[2].plot(time[:sample_rate], envelope_smooth[:sample_rate])
                axes[2].axhline(y=threshold, color='r', linestyle='--', label='Threshold')
                axes[2].set_title('Envelope')
                axes[2].set_xlabel('Time (s)')
                axes[2].legend()

                # Correlation
                axes[3].plot(correlation)
                axes[3].axhline(y=threshold_corr, color='r', linestyle='--', label='Detection threshold')
                axes[3].set_title('SYNC Pattern Correlation')
                axes[3].set_xlabel('Bit position')
                axes[3].legend()

                plt.tight_layout()
                plt.show()
            except ImportError:
                print("  (Install matplotlib for visualization: pip install matplotlib)")

        return None

    print(f"  Found {len(sync_positions)} potential SYNC positions")

    # ════════════════════════════════════════════════════════════════
    # STEP 6: Extract and decode messages
    # ════════════════════════════════════════════════════════════════
    print("Step 6: Decoding messages...")

    decoded_messages = []

    for pos in sync_positions:
        # Check if we have enough bits for full message
        if pos + MESSAGE_BITS > len(bits):
            continue

        # Extract message bits
        msg_bits = bits[pos:pos + MESSAGE_BITS]

        # Convert to bytes
        msg_bytes = bits_to_bytes(msg_bits.tolist())

        if len(msg_bytes) < 16:
            continue

        # Parse message fields
        sync_val = struct.unpack('>I', msg_bytes[0:4])[0]
        client_id = struct.unpack('>I', msg_bytes[4:8])[0]
        payload = msg_bytes[8:14]
        crc_received = struct.unpack('>H', msg_bytes[14:16])[0]

        # Verify CRC
        crc_calculated = calculate_crc16(msg_bytes[0:14])
        crc_valid = (crc_received == crc_calculated)

        # Try to decode payload as ASCII
        try:
            payload_text = payload.decode('ascii', errors='replace')
        except:
            payload_text = payload.hex()

        decoded_messages.append({
            'position': pos,
            'sync_valid': sync_val == SYNC_PATTERN,
            'client_id': client_id,
            'payload': payload_text,
            'payload_hex': payload.hex(),
            'crc_valid': crc_valid,
            'crc_received': crc_received,
            'crc_calculated': crc_calculated
        })

        if verbose:
            print(f"\n  Message at bit {pos}:")
            print(f"    SYNC: 0x{sync_val:08X} ({'VALID' if sync_val == SYNC_PATTERN else 'INVALID'})")
            print(f"    Client ID: {client_id} (0x{client_id:08X})")
            print(f"    Payload: \"{payload_text}\" (0x{payload.hex()})")
            print(f"    CRC: 0x{crc_received:04X} ({'VALID' if crc_valid else f'INVALID, expected 0x{crc_calculated:04X}'})")

    # ════════════════════════════════════════════════════════════════
    # STEP 7: Report results
    # ════════════════════════════════════════════════════════════════

    # Find valid messages (CRC OK)
    valid_messages = [m for m in decoded_messages if m['crc_valid'] and m['sync_valid']]

    print(f"\n{'='*60}")
    if valid_messages:
        # Use voting to find most common result
        from collections import Counter
        client_ids = [m['client_id'] for m in valid_messages]
        payloads = [m['payload'] for m in valid_messages]

        most_common_id = Counter(client_ids).most_common(1)[0][0]
        most_common_payload = Counter(payloads).most_common(1)[0][0]

        print(f"  WATERMARK DETECTED!")
        print(f"{'='*60}")
        print(f"\n  Client ID: {most_common_id} (0x{most_common_id:08X})")
        print(f"  Payload:   \"{most_common_payload}\"")
        print(f"  Valid messages found: {len(valid_messages)}")
        print(f"  Detection confidence: {len(valid_messages) / max(1, len(sync_positions)) * 100:.1f}%")
        print()

        result = {
            'detected': True,
            'client_id': most_common_id,
            'payload': most_common_payload,
            'valid_count': len(valid_messages),
            'total_sync': len(sync_positions)
        }
    else:
        print(f"  NO VALID WATERMARK DETECTED")
        print(f"{'='*60}")
        print(f"\n  SYNC patterns found: {len(sync_positions)}")
        print(f"  Valid messages: 0")
        print(f"\n  The audio may have been:")
        print(f"    - Recorded without watermark")
        print(f"    - Compressed/processed")
        print(f"    - Corrupted")
        print()

        result = {
            'detected': False,
            'sync_found': len(sync_positions),
            'messages_found': len(decoded_messages)
        }

    # Optional visualization
    if plot and valid_messages:
        try:
            import matplotlib.pyplot as plt

            fig, axes = plt.subplots(3, 1, figsize=(14, 8))

            # Time vector
            time = np.arange(len(audio)) / sample_rate

            # Show first 500ms
            show_samples = min(len(audio), int(sample_rate * 0.5))

            # Original audio
            axes[0].plot(time[:show_samples], audio[:show_samples], 'b-', linewidth=0.5)
            axes[0].set_title('Original Audio (first 500ms)')
            axes[0].set_ylabel('Amplitude')

            # Filtered (watermark carrier)
            axes[1].plot(time[:show_samples], filtered[:show_samples], 'g-', linewidth=0.5)
            axes[1].set_title(f'Extracted Carrier ({CARRIER_FREQ} Hz bandpass)')
            axes[1].set_ylabel('Amplitude')

            # Envelope with decoded bits
            axes[2].plot(time[:show_samples], envelope_smooth[:show_samples], 'r-', linewidth=1)
            axes[2].axhline(y=threshold, color='k', linestyle='--', alpha=0.5, label='Threshold')
            axes[2].set_title('Envelope (Demodulated OOK signal)')
            axes[2].set_ylabel('Amplitude')
            axes[2].set_xlabel('Time (s)')
            axes[2].legend()

            plt.suptitle(f'Watermark Detection - Client ID: {most_common_id}, Payload: "{most_common_payload}"')
            plt.tight_layout()
            plt.show()

        except ImportError:
            print("(Install matplotlib for visualization: pip install matplotlib)")

    return result


def main():
    parser = argparse.ArgumentParser(
        description='Decode ultrasonic watermarks from audio files',
        formatter_class=argparse.RawDescriptionHelpFormatter,
        epilog="""
Examples:
    python decoder_watermark.py recording.wav
    python decoder_watermark.py recording.wav --verbose
    python decoder_watermark.py recording.wav --plot

For more information, see ROADMAP_ULTRASONIC_WATERMARK.md
        """
    )
    parser.add_argument('audio_file', help='Path to WAV audio file')
    parser.add_argument('-v', '--verbose', action='store_true',
                        help='Print detailed debug information')
    parser.add_argument('-p', '--plot', action='store_true',
                        help='Show visualization plots (requires matplotlib)')

    args = parser.parse_args()

    result = decode_watermark(args.audio_file, args.verbose, args.plot)

    if result and result.get('detected'):
        sys.exit(0)  # Success
    else:
        sys.exit(1)  # Not found


if __name__ == '__main__':
    main()
