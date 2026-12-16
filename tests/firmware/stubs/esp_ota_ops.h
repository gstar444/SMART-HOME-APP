#pragma once
// Stand-in for ESP-IDF's OTA API (host-side compile only).
#include <cstdint>
inline int esp_ota_mark_app_valid_cancel_rollback() { return 0; }
