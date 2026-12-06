idf_component_register(SRCS "esp_ot_rcp.c"
                       INCLUDE_DIRS "."
                       PRIV_REQUIRES esp_driver_gpio esp_event nvs_flash openthread vfs)
