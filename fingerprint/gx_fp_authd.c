/*
 * Bridge LineageOS' "Touch to unlock at any time" setting to the stock
 * Goodix G-ABI HAL.
 *
 * The stock gxfingerprint.default.so checks the vendor.fp.auth property while
 * processing framebuffer blank events.  It only keeps the sensor in its
 * always-responsive FF mode when the value is exactly
 * "need_auth_screenoff"; otherwise it puts the chip to sleep when the screen
 * goes off.
 *
 * LineageOS stores the Settings toggle in Settings.Secure under
 * sfps_performant_auth_enabled_v2 (1 = allow unlocking while the screen is
 * off, 0 = require the screen on), persisted in
 * /data/system/users/0/settings_secure.xml (ABX binary XML).  This helper
 * mirrors that value into vendor.fp.auth.  Running in the fingerprint HAL
 * domain avoids any framework/app change.
 *
 * No periodic polling is used.  The daemon blocks in poll() on:
 *   - an inotify watch of /data/system/users/0, so a Settings toggle is
 *     reflected as soon as settings_secure.xml is replaced (before the next
 *     screen-off event, eliminating the HAL/property race);
 *   - /sys/class/graphics/fb0/show_blank_event, which mdss_fb notifies via
 *     sysfs_notify() on every blank/unblank.  When panel_power_on becomes 0
 *     (screen off / locked), the setting is read once more as a safety net.
 * The setting is also read once when the service starts.
 */

#include <errno.h>
#include <fcntl.h>
#include <limits.h>
#include <poll.h>
#include <signal.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/inotify.h>
#include <sys/stat.h>
#include <sys/system_properties.h>
#include <sys/types.h>
#include <unistd.h>

#include <android/log.h>

#define LOG_TAG "gx_fp_authd"
#define SETTING_KEY "sfps_performant_auth_enabled_v2"
#define SETTINGS_DIR "/data/system/users/0"
#define SETTINGS_NAME "settings_secure.xml"
#define SETTINGS_PATH SETTINGS_DIR "/" SETTINGS_NAME
#define SETTINGS_MAX_SIZE (512 * 1024)
#define BLANK_EVENT_PATH "/sys/class/graphics/fb0/show_blank_event"
#define PROP_NAME "vendor.fp.auth"
#define PROP_ENABLED "need_auth_screenoff"
#define PROP_DISABLED "unsupport"

static volatile sig_atomic_t g_stop;

static void handle_signal(int sig)
{
    (void)sig;
    g_stop = 1;
}

static const uint8_t *find_bytes(const uint8_t *haystack, size_t haystack_len,
                                 const void *needle, size_t needle_len)
{
    const uint8_t *n = needle;
    size_t i;

    if (needle_len == 0)
        return haystack;
    if (haystack_len < needle_len)
        return NULL;
    for (i = 0; i + needle_len <= haystack_len; i++) {
        if (haystack[i] == n[0] &&
            memcmp(haystack + i, needle, needle_len) == 0)
            return haystack + i;
    }
    return NULL;
}

/*
 * Return 1/0 for the current setting, or -1 if the settings file could not be
 * read or its format was not recognised.  If the key has never been written,
 * report 1 to match Settings' default (config_fingerprintWakeAndUnlock=true).
 */
static int read_screen_off_unlock_setting(void)
{
    static const uint8_t value_attr[] = { 0x00, 0x05, 0x00, 0x01 };
    uint8_t *buf;
    ssize_t total = 0;
    int fd;
    int result = -1;
    const uint8_t *key;
    size_t key_len = sizeof(SETTING_KEY) - 1;
    size_t search_limit;

    fd = open(SETTINGS_PATH, O_RDONLY | O_CLOEXEC);
    if (fd < 0)
        return -1;

    buf = malloc(SETTINGS_MAX_SIZE);
    if (!buf) {
        close(fd);
        return -1;
    }

    while (total < (ssize_t)SETTINGS_MAX_SIZE) {
        ssize_t n = read(fd, buf + total, SETTINGS_MAX_SIZE - total);
        if (n < 0) {
            if (errno == EINTR)
                continue;
            break;
        }
        if (n == 0) {
            result = 0;
            break;
        }
        total += n;
    }
    close(fd);

    if (result == 0) {
        key = find_bytes(buf, total, SETTING_KEY, key_len);
        if (!key) {
            /* Key absent: treat as default enabled. */
            result = 1;
        } else {
            const uint8_t *p = key + key_len;
            const uint8_t *end = buf + total;
            const uint8_t *attr;

            /* Skip the string terminator and look for attribute id 5
             * ("value", type string, length 1) followed by '0' or '1'. */
            search_limit = (size_t)(end - p);
            if (search_limit > 64)
                search_limit = 64;
            attr = find_bytes(p, search_limit, value_attr,
                              sizeof(value_attr));
            if (attr && (size_t)(end - attr) > sizeof(value_attr) + 1) {
                uint8_t v = attr[sizeof(value_attr)];
                if (v == '0' || v == '1') {
                    result = (v == '1') ? 1 : 0;
                }
            }
        }
    }

    free(buf);
    return result;
}

static void update_property(void)
{
    static int last_read_error = 0;
    char current[PROP_VALUE_MAX] = "";
    const char *desired;
    int setting = read_screen_off_unlock_setting();

    if (setting < 0) {
        if (!last_read_error) {
            __android_log_print(ANDROID_LOG_WARN, LOG_TAG,
                                "cannot read %s (errno=%d), keeping %s",
                                SETTINGS_PATH, errno, PROP_NAME);
            last_read_error = 1;
        }
        return;
    }
    last_read_error = 0;

    desired = (setting == 1) ? PROP_ENABLED : PROP_DISABLED;

    __system_property_get(PROP_NAME, current);
    if (!strcmp(current, desired))
        return;

    if (__system_property_set(PROP_NAME, desired) != 0) {
        __android_log_print(ANDROID_LOG_ERROR, LOG_TAG,
                            "failed to set %s=%s", PROP_NAME, desired);
        return;
    }
    __android_log_print(ANDROID_LOG_INFO, LOG_TAG,
                        "%s=%d -> %s=%s", SETTING_KEY, setting,
                        PROP_NAME, desired);
}

/*
 * Read /sys/class/graphics/fb0/show_blank_event and return panel_power_on
 * (0 = screen off, 1 = screen on), or -1 on failure.  Seeking to 0 and reading
 * also resets the kernfs poll event baseline.
 */
static int read_panel_power_on(int fd)
{
    char buf[64];
    ssize_t n;
    char *p;

    if (lseek(fd, 0, SEEK_SET) < 0)
        return -1;
    n = read(fd, buf, sizeof(buf) - 1);
    if (n <= 0)
        return -1;
    buf[n] = '\0';

    p = strstr(buf, "panel_power_on");
    if (!p)
        return -1;
    p = strchr(p, '=');
    if (!p)
        return -1;
    return atoi(p + 1);
}

static int setup_inotify(void)
{
    int fd;
    int wd;

    fd = inotify_init1(IN_CLOEXEC | IN_NONBLOCK);
    if (fd < 0) {
        __android_log_print(ANDROID_LOG_WARN, LOG_TAG,
                            "inotify_init1 failed: %d", errno);
        return -1;
    }

    wd = inotify_add_watch(fd, SETTINGS_DIR,
                           IN_CLOSE_WRITE | IN_MOVED_TO);
    if (wd < 0) {
        __android_log_print(ANDROID_LOG_WARN, LOG_TAG,
                            "inotify_add_watch(%s) failed: %d",
                            SETTINGS_DIR, errno);
        close(fd);
        return -1;
    }
    return fd;
}

/* Drain pending inotify events; return 1 if settings_secure.xml changed. */
static int consume_settings_events(int fd)
{
    char buf[sizeof(struct inotify_event) + NAME_MAX + 1]
        __attribute__((aligned(__alignof__(struct inotify_event))));
    int changed = 0;
    ssize_t len;

    while ((len = read(fd, buf, sizeof(buf))) > 0) {
        char *p = buf;
        while (p < buf + len) {
            struct inotify_event *ev = (struct inotify_event *)p;
            if (ev->len > 0 && !strcmp(ev->name, SETTINGS_NAME))
                changed = 1;
            p += sizeof(struct inotify_event) + ev->len;
        }
    }
    return changed;
}

int main(void)
{
    struct sigaction sa;
    struct pollfd fds[2];
    int fb_fd = -1;
    int inotify_fd = -1;
    int fb_idx = -1;
    int inotify_idx = -1;
    int nfds = 0;

    memset(&sa, 0, sizeof(sa));
    sa.sa_handler = handle_signal;
    sigaction(SIGTERM, &sa, NULL);
    sigaction(SIGINT, &sa, NULL);

    __android_log_print(ANDROID_LOG_INFO, LOG_TAG, "started (event-driven)");

    /* Establish the initial state (also clears the boot-time blank event). */
    update_property();

    fb_fd = open(BLANK_EVENT_PATH, O_RDONLY | O_CLOEXEC);
    if (fb_fd >= 0) {
        /* Initial read establishes the kernfs notification baseline. */
        (void)read_panel_power_on(fb_fd);
        fb_idx = nfds;
        fds[nfds].fd = fb_fd;
        fds[nfds].events = POLLPRI;
        fds[nfds].revents = 0;
        nfds++;
    } else {
        __android_log_print(ANDROID_LOG_WARN, LOG_TAG,
                            "cannot open %s: %d", BLANK_EVENT_PATH, errno);
    }

    inotify_fd = setup_inotify();
    if (inotify_fd >= 0) {
        inotify_idx = nfds;
        fds[nfds].fd = inotify_fd;
        fds[nfds].events = POLLIN;
        fds[nfds].revents = 0;
        nfds++;
    }

    if (nfds == 0) {
        __android_log_print(ANDROID_LOG_ERROR, LOG_TAG,
                            "no event sources available, exiting");
        return 1;
    }

    while (!g_stop) {
        int ret = poll(fds, nfds, -1);

        if (ret < 0) {
            if (errno == EINTR)
                continue;
            __android_log_print(ANDROID_LOG_ERROR, LOG_TAG,
                                "poll failed: %d", errno);
            break;
        }

        if (fb_idx >= 0 && (fds[fb_idx].revents & (POLLPRI | POLLERR))) {
            int power_on = read_panel_power_on(fb_fd);
            if (power_on == 0) {
                __android_log_print(ANDROID_LOG_DEBUG, LOG_TAG,
                                    "screen off event, refreshing setting");
                update_property();
            }
        }

        if (inotify_idx >= 0 && (fds[inotify_idx].revents & POLLIN)) {
            if (consume_settings_events(inotify_fd))
                update_property();
        }
    }

    if (fb_fd >= 0)
        close(fb_fd);
    if (inotify_fd >= 0)
        close(inotify_fd);

    __android_log_print(ANDROID_LOG_INFO, LOG_TAG, "stopped");
    return 0;
}