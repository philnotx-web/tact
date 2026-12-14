#ifndef TACT_VIRTUAL_DISPLAY_H
#define TACT_VIRTUAL_DISPLAY_H

#include <stdint.h>

/// Creates an invisible Retina display (macOS's private CGVirtualDisplay, the
/// same one screen-sharing tools use) that exists while this process runs.
/// Width and height are in points; the display has twice as many pixels.
/// Returns its display ID, or 0 if macOS refused.
/// `serial` should differ between runs: macOS may still hold on to the last one for a while.
uint32_t tact_virtual_display_create(const char *name, uint32_t widthPoints, uint32_t heightPoints, double refreshRate, uint32_t serial);

/// Removes the display again (it also goes away when the process ends).
void tact_virtual_display_destroy(void);

#endif
