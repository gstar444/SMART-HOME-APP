#include "discovery.h"

#include <WiFi.h>
#include <WiFiUdp.h>

#include "config_model.h"
#include "runtime.h"   // gBoardId

static const uint16_t kDiscoveryPort = 47808;   // ऐप इसी पोर्ट पर भेजता है
static WiFiUDP udp;
static bool udpUp = false;

void discoveryBegin() {
  if (udp.begin(kDiscoveryPort)) udpUp = true;
  else udpUp = false;
}

void discoveryTick() {
  if (!udpUp) return;
  int len = udp.parsePacket();
  if (len <= 0) return;
  char buf[32] = {0};
  int n = udp.read((uint8_t*)buf, sizeof(buf) - 1);
  if (n <= 0) return;
  buf[n] = '\0';
  // केवल हमारा संदेश: बाकी सब अनदेखा (सुरक्षा और शोर से बचाव)।
  if (strncmp(buf, "SHDISCOVER", 10) != 0) return;
  if (WiFi.status() != WL_CONNECTED) return;
  String ip = WiFi.localIP().toString();
  String reply = String("{\"id\":\"") + gBoardId + "\",\"ip\":\"" + ip + "\"}";
  udp.beginPacket(udp.remoteIP(), udp.remotePort());
  udp.write((const uint8_t*)reply.c_str(), reply.length());
  udp.endPacket();
}
