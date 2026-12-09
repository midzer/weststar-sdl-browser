/* Weststar SDL Browser — tells whether the browser crashed the last time it ran.
 * Each running browser holds an exclusive lock on a running-<id> file in the profile
 * and deletes it on a clean exit, so a file whose lock is free was left by a crash.
 * Copyright 2026 Andreas Røsdal
 * SPDX-License-Identifier: GPL-3.0-or-later
 */

#include "crashmark.h"
#include "plat/ns_fs.h"

#include "brand.h"
#include "security.h"

#include <string.h>

#ifdef G_OS_WIN32
#include <windows.h>
#else
#include <fcntl.h>
#include <sys/file.h>
#include <unistd.h>
#endif

#define NS_CRASHMARK_PREFIX "running-"
#define NS_CRASHMARK_ID_LEN 36

static char *g_mark_path;
#ifdef G_OS_WIN32
static HANDLE g_mark = INVALID_HANDLE_VALUE;
#else
static int g_mark = -1;
#endif

/* Returns the profile directory that holds the running-<id> files. */
static char *
crashmark_dir(void)
{
    return g_build_filename(ns_fs_user_config_dir(), NS_APP_DIR_NAME, NULL);
}

/* TRUE for "running-" followed by a UUID in its 8-4-4-4-12 text form. */
static gboolean
crashmark_name_valid(const char *name)
{
    if (!g_str_has_prefix(name, NS_CRASHMARK_PREFIX)) return FALSE;
    const char *id = name + strlen(NS_CRASHMARK_PREFIX);
    if (strlen(id) != NS_CRASHMARK_ID_LEN) return FALSE;
    for (size_t i = 0; i < NS_CRASHMARK_ID_LEN; i++) {
        gboolean dash_at = i == 8 || i == 13 || i == 18 || i == 23;
        if (dash_at ? id[i] != '-' : !g_ascii_isxdigit(id[i]))
            return FALSE;
    }
    return TRUE;
}

#ifdef G_OS_WIN32
/* CreateFileW with a UTF-8 path. */
static HANDLE
crashmark_open_file(const char *path, DWORD access, DWORD share,
                    DWORD disposition, DWORD flags)
{
    wchar_t *wpath = g_utf8_to_utf16(path, -1, NULL, NULL, NULL);
    HANDLE h = wpath ? CreateFileW(wpath, access, share, NULL, disposition,
                                   FILE_ATTRIBUTE_NORMAL | flags, NULL)
                     : INVALID_HANDLE_VALUE;
    g_free(wpath);
    return h;
}

/* Creates this browser's file, shared for deletion only, so no other browser can open it while it runs. */
static gboolean
crashmark_take(const char *path)
{
    g_mark = crashmark_open_file(path, GENERIC_READ | GENERIC_WRITE,
                                 FILE_SHARE_DELETE, CREATE_NEW, 0);
    return g_mark != INVALID_HANDLE_VALUE;
}

/* Deletes this browser's file; Windows removes it when the handle closes. */
static void
crashmark_release(void)
{
    if (g_mark == INVALID_HANDLE_VALUE) return;
    ns_fs_unlink(g_mark_path);
    CloseHandle(g_mark);
    g_mark = INVALID_HANDLE_VALUE;
}

/* TRUE when the file's browser no longer runs; the file is deleted as it closes. */
static gboolean
crashmark_claim_crashed(const char *path)
{
    HANDLE h = crashmark_open_file(path, GENERIC_READ | GENERIC_WRITE | DELETE,
                                   0, OPEN_EXISTING,
                                   FILE_FLAG_DELETE_ON_CLOSE);
    if (h == INVALID_HANDLE_VALUE) return FALSE;
    CloseHandle(h);
    return TRUE;
}
#else
/* Creates and locks this browser's file under a staging name, then renames it into place,
 * so no other browser ever sees it unlocked. */
static gboolean
crashmark_take(const char *path)
{
    char *staging = g_strconcat(path, ".new", NULL);
    int fd = open(staging, O_RDWR | O_CREAT | O_EXCL | O_CLOEXEC, 0600);
    gboolean taken = fd >= 0 && flock(fd, LOCK_EX | LOCK_NB) == 0 &&
                     ns_fs_rename(staging, path) == 0;
    if (!taken) {
        if (fd >= 0) close(fd);
        ns_fs_unlink(staging);
    } else {
        g_mark = fd;
    }
    g_free(staging);
    return taken;
}

/* Deletes this browser's file, then drops its lock. */
static void
crashmark_release(void)
{
    if (g_mark < 0) return;
    ns_fs_unlink(g_mark_path);
    close(g_mark);
    g_mark = -1;
}

/* TRUE when the file's lock can be taken, i.e. its browser crashed; deletes it. */
static gboolean
crashmark_claim_crashed(const char *path)
{
    int fd = open(path, O_RDWR | O_CLOEXEC);
    if (fd < 0) return FALSE;
    gboolean crashed = flock(fd, LOCK_EX | LOCK_NB) == 0 &&
                       ns_fs_unlink(path) == 0;
    close(fd);
    return crashed;
}
#endif

/* Deletes the files of crashed browsers; TRUE if there was one. */
static gboolean
crashmark_sweep(const char *dir)
{
    gboolean crashed = FALSE;
    NsDir *d = ns_dir_open(dir);
    if (!d) return FALSE;
    const char *name;
    while ((name = ns_dir_read_name(d))) {
        if (!crashmark_name_valid(name)) continue;
        char *path = g_build_filename(dir, name, NULL);
        if (g_strcmp0(path, g_mark_path) != 0 && crashmark_claim_crashed(path))
            crashed = TRUE;
        g_free(path);
    }
    ns_dir_close(d);
    return crashed;
}

/* Takes this browser's running file; returns TRUE if an earlier browser crashed. */
gboolean
ns_crashmark_open(void)
{
    if (g_mark_path) return FALSE;
    char *dir = crashmark_dir();
    ns_fs_mkdir_p(dir, 0700);
    char *id = ns_uuid_string_random();
    if (id) {
        char *name = g_strconcat(NS_CRASHMARK_PREFIX, id, NULL);
        g_mark_path = g_build_filename(dir, name, NULL);
        g_free(name);
        g_free(id);
        if (!crashmark_take(g_mark_path))
            g_clear_pointer(&g_mark_path, g_free);
    }
    gboolean crashed = crashmark_sweep(dir);
    g_free(dir);
    return crashed;
}

/* Clean exit: deletes this browser's running file. */
void
ns_crashmark_close(void)
{
    if (!g_mark_path) return;
    crashmark_release();
    g_clear_pointer(&g_mark_path, g_free);
}
