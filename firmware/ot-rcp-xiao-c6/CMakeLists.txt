# OpenThread RCP for the Seeed Studio XIAO ESP32C6 (spinel over native USB).
cmake_minimum_required(VERSION 3.22)

include($ENV{IDF_PATH}/tools/cmake/project.cmake)
# Build only main and what it depends on.
idf_build_set_property(MINIMAL_BUILD ON)
project(ot-rcp-xiao-c6)
