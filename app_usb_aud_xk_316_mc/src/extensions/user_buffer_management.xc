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
 * Processes 4 pairs of balanced inputs (8 ADC channels) into 4 USB output channels.
 * Implements: Diff = Hot(+) - Cold(-) with 24-bit saturation.
 *
 * Channel mapping (CORRECTED):
 *   ADC Input (8 channels from I2S):
 *     [0]=Hot1, [1]=Cold1, [2]=Hot2, [3]=Cold2, [4]=Hot3, [5]=Cold3, [6]=Hot4, [7]=Cold4
 *
 *   USB Output (4 channels):
 *     [0] = ADC[0] - ADC[1] = Hidrophone 1 differential
 *     [1] = ADC[2] - ADC[3] = Hidrophone 2 differential
 *     [2] = ADC[4] - ADC[5] = Hidrophone 3 differential
 *     [3] = ADC[6] - ADC[7] = Hidrophone 4 differential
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
}

#pragma unsafe arrays
void UserBufferManagement(unsigned sampsFromUsbToAudio[], unsigned sampsFromAudioToUsb[])
{
    int hot0  = (int)sampsFromAudioToUsb[0];
    int cold0 = (int)sampsFromAudioToUsb[1];
    int hot1  = (int)sampsFromAudioToUsb[2];
    int cold1 = (int)sampsFromAudioToUsb[3];
    int hot2  = (int)sampsFromAudioToUsb[4];
    int cold2 = (int)sampsFromAudioToUsb[5];
    int hot3  = (int)sampsFromAudioToUsb[6];
    int cold3 = (int)sampsFromAudioToUsb[7];

    sampsFromAudioToUsb[0] = (unsigned)saturate_24bit_msb((long long)hot0 - (long long)cold0);
    sampsFromAudioToUsb[1] = (unsigned)saturate_24bit_msb((long long)hot1 - (long long)cold1);
    sampsFromAudioToUsb[2] = (unsigned)saturate_24bit_msb((long long)hot2 - (long long)cold2);
    sampsFromAudioToUsb[3] = (unsigned)saturate_24bit_msb((long long)hot3 - (long long)cold3);
}
#endif
