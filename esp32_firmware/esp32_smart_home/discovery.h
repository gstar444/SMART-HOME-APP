#pragma once
#include <Arduino.h>

// UDP discovery: ऐप एक तय पोर्ट पर "SHDISCOVER" भेजता है, हर ESP32 अपना ID और IP लौटाता है।
void discoveryBegin();
void discoveryTick();
