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
 * reads that file and mirrors the value into vendor.fp.auth.  Running in the
 * fingerprint HAL domain avoids any framework/app change.
 */

#include <errno.h>
#include <fcntl.h>
#include <signal.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <sys/system_properties.h>
#include <sys/types.h>
#include <unistd.h>

#include <android/log.h>

#define LOG_TAG "gx_fp_authd"
#define SETTING_KEY "sfps_performant_auth_enabled_v2"
#define SETTINGS_PATH "/data/system/users/0/settings_secure.xml"
#define SETTINGS_MAX_SIZE (512 * 1024)
#define PROP_NAME "vendor.fp.auth"
#define PROP_ENABLED "need_auth_screenoff"
#define PROP_DISABLED "unsupport"
#define POLL_INTERVAL_MS 2000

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

int main(void)
{
    struct sigaction sa;

    memset(&sa, 0, sizeof(sa));
    sa.sa_handler = handle_signal;
    sigaction(SIGTERM, &sa, NULL);
    sigaction(SIGINT, &sa, NULL);

    __android_log_print(ANDROID_LOG_INFO, LOG_TAG, "started");

    while (!g_stop) {
        update_property();
        for (int i = 0; i < POLL_INTERVAL_MS / 100 && !g_stop; i++)
            usleep(100 * 1000);
    }

    __android_log_print(ANDROID_LOG_INFO, LOG_TAG, "stopped");
    return 0;
}