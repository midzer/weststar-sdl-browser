/* Weststar SDL Browser — tells whether the browser crashed the last time it ran.
 * Copyright 2026 Andreas Røsdal
 * SPDX-License-Identifier: GPL-3.0-or-later
 */

#ifndef NS_SDL_CRASHMARK_H
#define NS_SDL_CRASHMARK_H

#include <glib.h>

G_BEGIN_DECLS

gboolean ns_crashmark_open(void);
void     ns_crashmark_close(void);

G_END_DECLS

#endif
