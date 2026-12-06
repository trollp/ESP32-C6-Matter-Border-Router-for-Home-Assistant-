/*
 * OpenThread platform configuration for the XIAO ESP32C6 RCP.
 * Based on ESP-IDF examples/openthread/ot_rcp/main/esp_ot_config.h
 * (CC0-1.0, Espressif Systems), reduced to the USB-Serial-JTAG transport.
 *
 * SPDX-License-Identifier: CC0-1.0
 */

#pragma once

#include "esp_openthread_types.h"

#if !CONFIG_OPENTHREAD_RCP_USB_SERIAL_JTAG
#error "This firmware only supports spinel over USB-Serial-JTAG (CONFIG_OPENTHREAD_RCP_USB_SERIAL_JTAG=y)"
#endif

#define ESP_OPENTHREAD_DEFAULT_RADIO_CONFIG() \
    {                                         \
        .radio_mode = RADIO_MODE_NATIVE,      \
    }

#define ESP_OPENTHREAD_DEFAULT_HOST_CONFIG()                        \
    {                                                               \
        .host_connection_mode = HOST_CONNECTION_MODE_RCP_USB,       \
        .host_usb_config = USB_SERIAL_JTAG_DRIVER_CONFIG_DEFAULT(), \
    }

#define ESP_OPENTHREAD_DEFAULT_PORT_CONFIG()    \
    {                                           \
        .storage_partition_name = "nvs",        \
        .netif_queue_size = 10,                 \
        .task_queue_size = 10,                  \
    }
