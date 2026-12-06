/*
 * OpenThread Radio Co-Processor (RCP) for the Seeed Studio XIAO ESP32C6.
 *
 * Based on ESP-IDF examples/openthread/ot_rcp (CC0-1.0, Espressif Systems).
 * Changes from the example:
 *   - Spinel runs over the chip's native USB-Serial-JTAG port (the only USB
 *     port on the XIAO), selected in sdkconfig.defaults.
 *   - The XIAO's RF switch is powered and set to the on-board PCB antenna
 *     before the radio starts (see xiao_select_antenna(); Kconfig XIAO_ANTENNA).
 *   - The debug console, external-coexistence and IEEE 802.15.4 debug
 *     commands are left out: nothing but spinel may be written to the port.
 *
 * SPDX-License-Identifier: CC0-1.0
 */

#include "driver/gpio.h"
#include "esp_event.h"
#include "esp_openthread.h"
#include "esp_vfs_eventfd.h"
#include "nvs_flash.h"

#include "esp_ot_config.h"

#if !SOC_IEEE802154_SUPPORTED
#error "RCP is only supported for the SoCs which have IEEE 802.15.4 module"
#endif

/*
 * XIAO ESP32C6 antenna switch, as defined by Seeed's board support
 * (arduino-esp32 variants/XIAO_ESP32C6: WIFI_ENABLE = 3, WIFI_ANT_CONFIG = 14).
 *   GPIO3  LOW  = power the RF switch
 *   GPIO14 LOW  = on-board PCB antenna   (HIGH = external U.FL antenna)
 * Without this the switch is unpowered and the radio's range is very poor.
 */
#define XIAO_RF_SWITCH_ENABLE_GPIO GPIO_NUM_3
#define XIAO_RF_ANTENNA_SELECT_GPIO GPIO_NUM_14

static void xiao_select_antenna(void)
{
#if CONFIG_XIAO_ANTENNA_UNTOUCHED
    return;
#else
    const gpio_config_t io = {
        .pin_bit_mask = (1ULL << XIAO_RF_SWITCH_ENABLE_GPIO) | (1ULL << XIAO_RF_ANTENNA_SELECT_GPIO),
        .mode = GPIO_MODE_OUTPUT,
        .pull_up_en = GPIO_PULLUP_DISABLE,
        .pull_down_en = GPIO_PULLDOWN_DISABLE,
        .intr_type = GPIO_INTR_DISABLE,
    };
    ESP_ERROR_CHECK(gpio_config(&io));
    ESP_ERROR_CHECK(gpio_set_level(XIAO_RF_SWITCH_ENABLE_GPIO, 0));
#if CONFIG_XIAO_ANTENNA_EXTERNAL
    ESP_ERROR_CHECK(gpio_set_level(XIAO_RF_ANTENNA_SELECT_GPIO, 1));
#else
    ESP_ERROR_CHECK(gpio_set_level(XIAO_RF_ANTENNA_SELECT_GPIO, 0));
#endif
#endif
}

void app_main(void)
{
    xiao_select_antenna();

    // Used eventfds: the OpenThread task queue and the radio driver.
    esp_vfs_eventfd_config_t eventfd_config = {
        .max_fds = 2,
    };

    ESP_ERROR_CHECK(nvs_flash_init());
    ESP_ERROR_CHECK(esp_event_loop_create_default());
    ESP_ERROR_CHECK(esp_vfs_eventfd_register(&eventfd_config));

    static esp_openthread_config_t config = {
        .netif_config = {0},
        .platform_config = {
            .radio_config = ESP_OPENTHREAD_DEFAULT_RADIO_CONFIG(),
            .host_config = ESP_OPENTHREAD_DEFAULT_HOST_CONFIG(),
            .port_config = ESP_OPENTHREAD_DEFAULT_PORT_CONFIG(),
        },
    };

    ESP_ERROR_CHECK(esp_openthread_start(&config));
}
