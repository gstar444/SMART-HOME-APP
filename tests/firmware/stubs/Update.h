#pragma once
// Stand-in for arduino-esp32's Update library (host-side compile only).
#include <cstddef>
#include <cstdint>
#define UPDATE_SIZE_UNKNOWN ((size_t)-1)
struct UpdateClass {
  bool begin(size_t) { return true; }
  size_t write(const uint8_t*, size_t n) { return n; }
  bool end(bool) { return true; }
  void abort() {}
  void setMD5(const char*) {}
};
inline UpdateClass Update;
