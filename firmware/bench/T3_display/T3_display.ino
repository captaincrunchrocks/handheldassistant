// T3 - Display: Waveshare 2.9" 296x128 B/W raw panel on the EE04 24-pin connector.
// Library: GxEPD2 (Library Manager, by Jean-Marc Zingg) + Adafruit GFX (installed with it).
//
// Waveshare has shipped this panel with different driver chips. If the screen stays
// blank or shows noise, change PANEL below and try the next one.
//   1 = GxEPD2_290_T94_V2  (Waveshare 2.9" V2, SSD1680)   <- try first
//   2 = GxEPD2_290_T94     (GDEM029T94, SSD1680)
//   3 = GxEPD2_290_BS      (DEPG0290BS)
//   4 = GxEPD2_290         (old V1, IL3820)
#define PANEL 1

#include <SPI.h>
#include <GxEPD2_BW.h>
#include <Fonts/FreeSansBold12pt7b.h>
#include <Fonts/FreeSans9pt7b.h>

// EE04 pins (from Seeed's V1.2 KiCad files)
#define EPD_CS   44
#define EPD_DC   10
#define EPD_RST  38
#define EPD_BUSY 4
#define EPD_SCK  7
#define EPD_MOSI 9
#define EPD_PWR  43   // drives a load switch: HIGH = panel powered

#if PANEL == 1
GxEPD2_BW<GxEPD2_290_T94_V2, GxEPD2_290_T94_V2::HEIGHT> display(GxEPD2_290_T94_V2(EPD_CS, EPD_DC, EPD_RST, EPD_BUSY));
#elif PANEL == 2
GxEPD2_BW<GxEPD2_290_T94, GxEPD2_290_T94::HEIGHT> display(GxEPD2_290_T94(EPD_CS, EPD_DC, EPD_RST, EPD_BUSY));
#elif PANEL == 3
GxEPD2_BW<GxEPD2_290_BS, GxEPD2_290_BS::HEIGHT> display(GxEPD2_290_BS(EPD_CS, EPD_DC, EPD_RST, EPD_BUSY));
#else
GxEPD2_BW<GxEPD2_290, GxEPD2_290::HEIGHT> display(GxEPD2_290(EPD_CS, EPD_DC, EPD_RST, EPD_BUSY));
#endif

void drawTestScreen(const char *line3) {
  display.setRotation(1);                 // landscape, 296 x 128
  display.setFullWindow();
  display.firstPage();
  do {
    display.fillScreen(GxEPD_WHITE);
    display.drawRect(0, 0, display.width(), display.height(), GxEPD_BLACK);  // edge check
    display.setTextColor(GxEPD_BLACK);
    display.setFont(&FreeSansBold12pt7b);
    display.setCursor(8, 28);
    display.print("Handheld Assistant");
    display.setFont(&FreeSans9pt7b);
    display.setCursor(8, 56);
    display.printf("T3 display  PANEL=%d", PANEL);
    display.setCursor(8, 80);
    display.print(line3);
    // corner markers: all four must be visible
    display.fillRect(2, display.height() - 12, 10, 10, GxEPD_BLACK);
    display.fillRect(display.width() - 12, display.height() - 12, 10, 10, GxEPD_BLACK);
    // grey-scale check bars (dither)
    for (int x = 150; x < 290; x += 2) display.drawFastVLine(x, 92, 20, GxEPD_BLACK);
  } while (display.nextPage());
}

void setup() {
  Serial.begin(115200);
  uint32_t t0 = millis();
  while (!Serial && millis() - t0 < 5000) delay(10);
  Serial.println("=== T3 display ===");

  pinMode(EPD_PWR, OUTPUT);
  digitalWrite(EPD_PWR, HIGH);            // power the panel
  delay(50);

  SPI.begin(EPD_SCK, -1, EPD_MOSI, EPD_CS);
  display.init(115200, true, 2, false);   // serial diag on, initial refresh, 2 ms reset pulse

  uint32_t t = millis();
  drawTestScreen("Full refresh OK?");
  Serial.printf("Full refresh took %u ms\n", millis() - t);

  // partial refresh test: a counter box
  for (int i = 1; i <= 5; i++) {
    display.setPartialWindow(8, 86, 130, 30);
    t = millis();
    display.firstPage();
    do {
      display.fillScreen(GxEPD_WHITE);
      display.setCursor(10, 106);
      display.printf("partial %d/5", i);
    } while (display.nextPage());
    Serial.printf("Partial refresh %d took %u ms\n", i, millis() - t);
    delay(1000);
  }

  display.hibernate();                    // panel to deep sleep
  digitalWrite(EPD_PWR, LOW);             // and cut its power: the image stays
  Serial.println("Done. Image should stay after power-off.");
}

void loop() {}
