// Copyright 2017-2025 XMOS LIMITED.
// This Software is subject to the terms of the XMOS Public Licence: Version 1.

#include <xs1.h>
#include <platform.h>
#include <string.h>

#include "xua.h"
#include "xud_device.h"

#ifndef USB_LOOPBACK
#define USB_LOOPBACK (0)
#endif

#ifndef DIFFERENTIAL_INPUT
#define DIFFERENTIAL_INPUT (0)
#endif

#ifndef WATERMARK_ENABLED
#define WATERMARK_ENABLED (0)
#endif

#if WATERMARK_ENABLED
#include "watermark_ultrasonic.h"
#endif

#if USB_LOOPBACK
#define _MIN_USB_CHANS XUA_MIN(NUM_USB_CHAN_OUT, NUM_USB_CHAN_IN)
#pragma unsafe arrays
void UserBufferManagement(unsigned sampsFromUsbToAudio[], unsigned sampsFromAudioToUsb[])
{
    for(int i = 0; i < _MIN_USB_CHANS; i++)
    {
        sampsFromAudioToUsb[i] = sampsFromUsbToAudio[i];
    }
    for(int i=_MIN_USB_CHANS; i<NUM_USB_CHAN_IN; i++)
    {
        sampsFromAudioToUsb[i] = 0;
    }
}
#endif

#if DIFFERENTIAL_INPUT
/*
 * Differential Input Processing for Balanced Hydrophones
 *
 * Processes 4 pairs of balanced inputs (8 ADC channels) into 4 USB output channels,
 * with real-time monitoring to 8 DAC output channels.
 *
 * Implements: Diff = Hot(+) - Cold(-) with 24-bit saturation.
 *
 * Channel mapping:
 *   ADC Input (8 channels from I2S):
 *     [0]=Hot1, [1]=Cold1, [2]=Hot2, [3]=Cold2, [4]=Hot3, [5]=Cold3, [6]=Hot4, [7]=Cold4
 *
 *   USB Output (4 channels to host):
 *     [0] = ADC[0] - ADC[1] = Hydrophone 1 differential
 *     [1] = ADC[2] - ADC[3] = Hydrophone 2 differential
 *     [2] = ADC[4] - ADC[5] = Hydrophone 3 differential
 *     [3] = ADC[6] - ADC[7] = Hydrophone 4 differential
 *
 *   DAC Output (8 channels for monitoring):
 *     [0],[1] = Hydrophone 1 differential (duplicated to both channels)
 *     [2],[3] = Hydrophone 2 differential (duplicated to both channels)
 *     [4],[5] = Hydrophone 3 differential (duplicated to both channels)
 *     [6],[7] = Hydrophone 4 differential (duplicated to both channels)
 *
 * Sample format: 24-bit signed audio MSB-aligned in 32-bit unsigned container
 *   Valid range: 0x80000000 to 0x7FFFFF00 (bits 31:8 contain audio, bits 7:0 are padding)
 */

#define SAMPLE_MAX_24BIT  ((int)0x7FFFFF00)
#define SAMPLE_MIN_24BIT  ((int)0x80000000)

#define NUM_DIFFERENTIAL_PAIRS 4

static inline int saturate_24bit_msb(long long val)
{
    if(val > SAMPLE_MAX_24BIT)
    {
        return SAMPLE_MAX_24BIT;
    }
    if(val < SAMPLE_MIN_24BIT)
    {
        return SAMPLE_MIN_24BIT;
    }
    return (int)val;
}

void UserBufferManagementInit(unsigned sampFreq)
{
#if WATERMARK_ENABLED
    // Initialize ultrasonic watermark generator with current sample frequency
    watermark_init(sampFreq);
#endif
}

#pragma unsafe arrays
void UserBufferManagement(unsigned sampsFromUsbToAudio[], unsigned sampsFromAudioToUsb[])
{
    /* Read 8 ADC channels (4 Hot/Cold pairs) */
    int hot0  = (int)sampsFromAudioToUsb[0];
    int cold0 = (int)sampsFromAudioToUsb[1];
    int hot1  = (int)sampsFromAudioToUsb[2];
    int cold1 = (int)sampsFromAudioToUsb[3];
    int hot2  = (int)sampsFromAudioToUsb[4];
    int cold2 = (int)sampsFromAudioToUsb[5];
    int hot3  = (int)sampsFromAudioToUsb[6];
    int cold3 = (int)sampsFromAudioToUsb[7];

    /* Calculate 4 differential signals with saturation */
    unsigned diff0 = (unsigned)saturate_24bit_msb((long long)hot0 - (long long)cold0);
    unsigned diff1 = (unsigned)saturate_24bit_msb((long long)hot1 - (long long)cold1);
    unsigned diff2 = (unsigned)saturate_24bit_msb((long long)hot2 - (long long)cold2);
    unsigned diff3 = (unsigned)saturate_24bit_msb((long long)hot3 - (long long)cold3);

#if WATERMARK_ENABLED
    /* Generate ultrasonic watermark sample (21kHz carrier, OOK modulated) */
    int watermark = watermark_get_sample();

    /* Add watermark to all differential channels */
    /* Watermark is already scaled to -50dB in watermark_get_sample() */
    diff0 = (unsigned)saturate_24bit_msb((long long)(int)diff0 + (long long)watermark);
    diff1 = (unsigned)saturate_24bit_msb((long long)(int)diff1 + (long long)watermark);
    diff2 = (unsigned)saturate_24bit_msb((long long)(int)diff2 + (long long)watermark);
    diff3 = (unsigned)saturate_24bit_msb((long long)(int)diff3 + (long long)watermark);
#endif

    /* Send to USB host (4 channels) */
    sampsFromAudioToUsb[0] = diff0;
    sampsFromAudioToUsb[1] = diff1;
    sampsFromAudioToUsb[2] = diff2;
    sampsFromAudioToUsb[3] = diff3;

    /* Send to DAC for real-time monitoring (8 channels) */
    /* Each differential signal goes to a pair of output channels */
    sampsFromUsbToAudio[0] = diff0;  /* DAC 1 = Hydrophone 1 */
    sampsFromUsbToAudio[1] = diff0;  /* DAC 2 = Hydrophone 1 */
    sampsFromUsbToAudio[2] = diff1;  /* DAC 3 = Hydrophone 2 */
    sampsFromUsbToAudio[3] = diff1;  /* DAC 4 = Hydrophone 2 */
    sampsFromUsbToAudio[4] = diff2;  /* DAC 5 = Hydrophone 3 */
    sampsFromUsbToAudio[5] = diff2;  /* DAC 6 = Hydrophone 3 */
    sampsFromUsbToAudio[6] = diff3;  /* DAC 7 = Hydrophone 4 */
    sampsFromUsbToAudio[7] = diff3;  /* DAC 8 = Hydrophone 4 */
}
#endif
