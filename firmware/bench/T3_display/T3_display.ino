// T3 - Display: Waveshare 5.83" 648x480 B/W raw panel on the EE04 24-pin connector.
// Library: GxEPD2 (Library Manager, by Jean-Marc Zingg) + Adafruit GFX (installed with it).
//
// Panel makers ship the same size with different driver chips. If the screen stays
// blank or shows noise, change PANEL below and try the next one for your panel.
//   5.83" 648x480 (the panel in this build)
//   5 = GxEPD2_583_T8            (GDEW0583T8, EK79655/GD7965; Waveshare 5.83" V2)  <- try first
//   6 = GxEPD2_583_GDEQ0583T31   (GDEQ0583T31, UC8179)
//   2.9" 296x128 (earlier design; kept so the spare panel can still be tested)
//   1 = GxEPD2_290_T94_V2  (Waveshare 2.9" V2, SSD1680)
//   2 = GxEPD2_290_T94     (GDEM029T94, SSD1680)
//   3 = GxEPD2_290_BS      (DEPG0290BS)
//   4 = GxEPD2_290         (old V1, IL3820)
#define PANEL 5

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

#if PANEL == 5
GxEPD2_BW<GxEPD2_583_T8, GxEPD2_583_T8::HEIGHT> display(GxEPD2_583_T8(EPD_CS, EPD_DC, EPD_RST, EPD_BUSY));
#elif PANEL == 6
GxEPD2_BW<GxEPD2_583_GDEQ0583T31, GxEPD2_583_GDEQ0583T31::HEIGHT> display(GxEPD2_583_GDEQ0583T31(EPD_CS, EPD_DC, EPD_RST, EPD_BUSY));
#elif PANEL == 1
GxEPD2_BW<GxEPD2_290_T94_V2, GxEPD2_290_T94_V2::HEIGHT> display(GxEPD2_290_T94_V2(EPD_CS, EPD_DC, EPD_RST, EPD_BUSY));
#elif PANEL == 2
GxEPD2_BW<GxEPD2_290_T94, GxEPD2_290_T94::HEIGHT> display(GxEPD2_290_T94(EPD_CS, EPD_DC, EPD_RST, EPD_BUSY));
#elif PANEL == 3
GxEPD2_BW<GxEPD2_290_BS, GxEPD2_290_BS::HEIGHT> display(GxEPD2_290_BS(EPD_CS, EPD_DC, EPD_RST, EPD_BUSY));
#else
GxEPD2_BW<GxEPD2_290, GxEPD2_290::HEIGHT> display(GxEPD2_290(EPD_CS, EPD_DC, EPD_RST, EPD_BUSY));
#endif

#if PANEL >= 5
const int ROT = 0;                        // 5.83" is natively landscape, 648 x 480
#else
const int ROT = 1;                        // 2.9" turned to landscape, 296 x 128
#endif

void drawTestScreen(const char *line3) {
  display.setRotation(ROT);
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
    // dither check bars: fine lines should look grey, evenly
    int bx = display.width() / 2, bw = display.width() / 2 - 10;
    for (int x = bx; x < bx + bw; x += 2) display.drawFastVLine(x, 92, 20, GxEPD_BLACK);
#if PANEL >= 5
    // big screen only: text sizes for the meeting UI, and a sample task list
    display.setFont(&FreeSansBold12pt7b);
    display.setCursor(8, 160);
    display.print("Today  -  Mon 21 Dec");
    display.setFont(&FreeSans9pt7b);
    const char *rows[] = {"[ ] Call the bank", "[ ] Send slides to Omar", "[x] Buy milk",
                          "10:00  Design review", "14:30  1:1"};
    for (int i = 0; i < 5; i++) { display.setCursor(16, 195 + i * 28); display.print(rows[i]); }
    display.drawLine(8, 340, display.width() - 8, 340, GxEPD_BLACK);
    display.setCursor(16, 370);
    display.print("REC 00:42:17   level |||||||      BLE ok");
#endif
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
  Serial.printf("Panel %d: %u x %u\n", PANEL, display.epd2.WIDTH, display.epd2.HEIGHT);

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
