/*
 * Firmware loader for Samsung TV cameras (VG-STC2000/3000/4000/5000).
 *
 * Protocol and camera table based on samsung-tvcam-fwloader by Ondrej Zary:
 * https://github.com/ondrej-zary/samsung-tvcam-fwloader
 * Copyright (c) 2025 Ondrej Zary (loader protocol; firmware files excluded)
 *
 * macOS-oriented path handling: firmware is resolved from
 * SAMSUNG_TVCAM_FW_DIR, the app bundle, or the Homebrew prefix.
 *
 * SPDX-License-Identifier: GPL-3.0-only
 */

#if !defined(__APPLE__)
#define _DEFAULT_SOURCE
#endif

#include <errno.h>
#include <fcntl.h>
#include <getopt.h>
#include <limits.h>
#include <stdbool.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <unistd.h>

#if defined(__APPLE__)
#include <mach-o/dyld.h>
#endif

#if defined(__has_include)
#  if __has_include(<libusb.h>)
#    include <libusb.h>
#  elif __has_include(<libusb-1.0/libusb.h>)
#    include <libusb-1.0/libusb.h>
#  else
#    error "libusb headers not found"
#  endif
#else
#  include <libusb.h>
#endif

#ifndef PATH_MAX
#define PATH_MAX 4096
#endif

#define TIMEOUT 1000

#define AIT_IDX 0x600
#define AIT_CMD_UPLOAD 0x03
#define AIT_CMD_FW 0x04
#define AIT_FW_CHUNK_SIZE 32

#define MAX_REQ_FW 0xde
#define MAX_FW_CHUNK_SIZE 4088

enum cam_type { CAM_AIT, CAM_MAX };

struct camera {
    const char *name;
    uint16_t vendor;
    uint16_t product;
    enum cam_type type;
    const char *firmware;
};

static const struct camera cameras[] = {
    { .name = "VG-STC2000", .vendor = 0x04e8, .product = 0x2059, .type = CAM_MAX, .firmware = "raptor_firmware.img" },
    { .name = "VG-STC3000", .vendor = 0x04e8, .product = 0x205c, .type = CAM_AIT, .firmware = "FalconFW.bin" },
    { .name = "VG-STC4000", .vendor = 0x04e8, .product = 0x2061, .type = CAM_AIT, .firmware = "FalconPlus_FW.bin" },
    { .name = "VG-STC5000", .vendor = 0x04e8, .product = 0x2065, .type = CAM_AIT, .firmware = "Heron_Ext_FW.bin" },
    { .name = NULL }
};

static bool dir_exists(const char *path) {
    struct stat st;
    return path && path[0] && stat(path, &st) == 0 && S_ISDIR(st.st_mode);
}

static bool executable_dir(char *out, size_t out_len) {
    char buf[PATH_MAX];

#if defined(__APPLE__)
    uint32_t size = sizeof(buf);
    if (_NSGetExecutablePath(buf, &size) != 0) {
        return false;
    }
#else
    ssize_t n = readlink("/proc/self/exe", buf, sizeof(buf) - 1);
    if (n < 0) {
        return false;
    }
    buf[n] = '\0';
#endif

    char resolved[PATH_MAX];
    if (!realpath(buf, resolved)) {
        snprintf(resolved, sizeof(resolved), "%s", buf);
    }

    char *slash = strrchr(resolved, '/');
    if (!slash) {
        return false;
    }
    *slash = '\0';
    snprintf(out, out_len, "%s", resolved);
    return true;
}

static const char *firmware_dir(void) {
    static char cached[PATH_MAX];
    static bool resolved = false;
    if (resolved) {
        return cached;
    }
    resolved = true;

    const char *env = getenv("SAMSUNG_TVCAM_FW_DIR");
    if (env && env[0] && dir_exists(env)) {
        snprintf(cached, sizeof(cached), "%s", env);
        return cached;
    }

    char exe_dir[PATH_MAX];
    if (executable_dir(exe_dir, sizeof(exe_dir))) {
        char candidate[PATH_MAX];

        snprintf(candidate, sizeof(candidate), "%s/../Resources/firmware", exe_dir);
        if (dir_exists(candidate)) {
            realpath(candidate, cached);
            return cached;
        }

        snprintf(candidate, sizeof(candidate), "%s/../share/samcam/firmware", exe_dir);
        if (dir_exists(candidate)) {
            realpath(candidate, cached);
            return cached;
        }

        snprintf(candidate, sizeof(candidate), "%s/firmware", exe_dir);
        if (dir_exists(candidate)) {
            realpath(candidate, cached);
            return cached;
        }
    }

    const char *fallbacks[] = {
        "/opt/homebrew/share/samcam/firmware",
        "/usr/local/share/samcam/firmware",
        "firmware",
        NULL
    };
    for (int i = 0; fallbacks[i]; i++) {
        if (dir_exists(fallbacks[i])) {
            if (!realpath(fallbacks[i], cached)) {
                snprintf(cached, sizeof(cached), "%s", fallbacks[i]);
            }
            return cached;
        }
    }

    snprintf(cached, sizeof(cached), "firmware");
    return cached;
}

static int ait_cmd(libusb_device_handle *handle, uint8_t *data, uint16_t val, uint16_t len) {
    int req = 1 | LIBUSB_ENDPOINT_OUT;
    int req_type = LIBUSB_REQUEST_TYPE_CLASS | LIBUSB_ENDPOINT_OUT;
    return libusb_control_transfer(handle, req_type, req, val << 8, AIT_IDX, data, len, TIMEOUT);
}

static bool ait_upload_fw_uvc(libusb_device_handle *handle, FILE *f) {
    uint8_t cmd[8] = { 0x01, 0x00, 0x03 };
    int cnt = ait_cmd(handle, cmd, AIT_CMD_FW, sizeof(cmd));
    if (cnt < 0) {
        fprintf(stderr, "Error sending FW load command: %s\n", libusb_strerror(cnt));
        return false;
    }

    while (!feof(f)) {
        uint8_t buf[AIT_FW_CHUNK_SIZE];
        memset(buf, 0, sizeof(buf));
        cnt = (int)fread(buf, 1, AIT_FW_CHUNK_SIZE, f);
        if (cnt < AIT_FW_CHUNK_SIZE && ferror(f)) {
            fprintf(stderr, "Error reading firmware file: %s\n", strerror(errno));
            return false;
        }
        if (cnt == 0) {
            break;
        }
        cnt = ait_cmd(handle, buf, AIT_CMD_UPLOAD, AIT_FW_CHUNK_SIZE);
        if (cnt < 0) {
            fprintf(stderr, "Error uploading FW: %s\n", libusb_strerror(cnt));
            return false;
        }
    }

    cmd[1] = 0x01;
    cnt = ait_cmd(handle, cmd, AIT_CMD_FW, sizeof(cmd));
    if (cnt < 0) {
        fprintf(stderr, "Error sending FW boot command: %s\n", libusb_strerror(cnt));
        return false;
    }

    return true;
}

static bool max_upload_fw(libusb_device_handle *handle, FILE *f) {
    uint8_t req_type = LIBUSB_REQUEST_TYPE_VENDOR | LIBUSB_RECIPIENT_INTERFACE;
    int err = libusb_control_transfer(handle, req_type, MAX_REQ_FW - 1, 0, 0, NULL, 0, TIMEOUT);
    if (err < 0) {
        fprintf(stderr, "Error starting FW upload: %s\n", libusb_strerror(err));
        return false;
    }

    int i = 0;
    while (!feof(f)) {
        uint8_t buf[MAX_FW_CHUNK_SIZE];
        memset(buf, 0, sizeof(buf));
        int read_cnt = (int)fread(buf, 1, MAX_FW_CHUNK_SIZE, f);
        if (read_cnt < MAX_FW_CHUNK_SIZE && ferror(f)) {
            fprintf(stderr, "Error reading firmware file: %s\n", strerror(errno));
            return false;
        }
        if (read_cnt == 0) {
            break;
        }

        err = libusb_control_transfer(
            handle,
            req_type,
            MAX_REQ_FW,
            (uint16_t)(i >> 16),
            (uint16_t)(i & 0xffff),
            buf,
            MAX_FW_CHUNK_SIZE,
            TIMEOUT
        );
        if (err != MAX_FW_CHUNK_SIZE) {
            fprintf(stderr, "Error uploading FW chunk %d: %s\n", i, libusb_strerror(err));
            return false;
        }
        i++;
    }

    return true;
}

static bool resolve_firmware_path(const char *filename, char *resolved, size_t resolved_len) {
    if (!filename || !filename[0]) {
        return false;
    }

    if (filename[0] == '/' || (filename[0] == '.' && filename[1] == '/')) {
        snprintf(resolved, resolved_len, "%s", filename);
        return true;
    }

    snprintf(resolved, resolved_len, "%s/%s", firmware_dir(), filename);
    return true;
}

static bool upload_fw(libusb_device_handle *handle, const char *filename, enum cam_type type) {
    char path[PATH_MAX];
    if (!resolve_firmware_path(filename, path, sizeof(path))) {
        fprintf(stderr, "Invalid firmware path\n");
        return false;
    }

    FILE *f = fopen(path, "rb");
    if (!f) {
        fprintf(stderr, "Error opening firmware file %s: %s\n", path, strerror(errno));
        fprintf(stderr, "Set SAMSUNG_TVCAM_FW_DIR to the directory that contains the firmware images.\n");
        return false;
    }

    bool ret = (type == CAM_MAX) ? max_upload_fw(handle, f) : ait_upload_fw_uvc(handle, f);
    fclose(f);
    return ret;
}

static const struct camera *find_camera(uint16_t vendor, uint16_t product) {
    for (int i = 0; cameras[i].name; i++) {
        if (cameras[i].vendor == vendor && cameras[i].product == product) {
            return &cameras[i];
        }
    }
    return NULL;
}

static bool prepare_handle(libusb_device_handle *handle) {
    int err = libusb_kernel_driver_active(handle, 0);
    if (err == 1) {
        err = libusb_detach_kernel_driver(handle, 0);
        if (err) {
            fprintf(stderr, "Could not detach kernel driver: %s\n", libusb_strerror(err));
            return false;
        }
    } else if (err < 0 &&
               err != LIBUSB_ERROR_NOT_SUPPORTED &&
               err != LIBUSB_ERROR_NOT_FOUND) {
        fprintf(stderr, "Could not query kernel driver: %s\n", libusb_strerror(err));
        return false;
    }

    err = libusb_claim_interface(handle, 0);
    if (err) {
        fprintf(stderr, "Could not claim interface 0: %s\n", libusb_strerror(err));
        return false;
    }

    return true;
}

static void release_handle(libusb_device_handle *handle) {
    libusb_release_interface(handle, 0);
}

static int usage(char *argv[]) {
    fprintf(stderr, "Usage:\n");
    fprintf(stderr, "  %s -a\n", argv[0]);
    fprintf(stderr, "  %s -V vendor -P product -t max|ait -f firmware.bin\n", argv[0]);
    fprintf(stderr, "\nLoad firmware for Samsung VG-STC2000/3000/4000/5000 TV cameras.\n");
    fprintf(stderr, "Firmware directory resolution order:\n");
    fprintf(stderr, "  SAMSUNG_TVCAM_FW_DIR, app bundle Resources/firmware,\n");
    fprintf(stderr, "  ../share/samcam/firmware, Homebrew share/samcam/firmware, ./firmware\n");
    return EXIT_FAILURE;
}

static bool load_camera(libusb_device *device, const struct camera *cam, const char *firmware_override) {
    libusb_device_handle *handle = NULL;
    int err = libusb_open(device, &handle);
    if (err) {
        fprintf(stderr, "Error opening USB device: %s\n", libusb_strerror(err));
        return false;
    }

    if (!prepare_handle(handle)) {
        libusb_close(handle);
        return false;
    }

    const char *fw = firmware_override ? firmware_override : cam->firmware;
    printf("Uploading %s to %s (%04x:%04x)...\n", fw, cam->name, cam->vendor, cam->product);

    bool ok = upload_fw(handle, fw, cam->type);
    release_handle(handle);
    libusb_close(handle);

    if (!ok) {
        fprintf(stderr, "Firmware upload failed for %s.\n", cam->name);
        return false;
    }

    printf("Firmware upload complete. Waiting for device to re-enumerate...\n");
    sleep(2);
    return true;
}

int main(int argc, char *argv[]) {
    bool all = false;
    uint16_t vendor = 0;
    uint16_t product = 0;
    char *firmware_path = NULL;
    char *cam_type = NULL;
    int opt;

    while ((opt = getopt(argc, argv, "aV:P:f:t:h")) != -1) {
        switch (opt) {
        case 'a':
            all = true;
            break;
        case 'V':
            vendor = (uint16_t)strtoul(optarg, NULL, 16);
            break;
        case 'P':
            product = (uint16_t)strtoul(optarg, NULL, 16);
            break;
        case 'f':
            firmware_path = optarg;
            break;
        case 't':
            cam_type = optarg;
            break;
        case 'h':
        default:
            return usage(argv);
        }
    }

    int err = libusb_init(NULL);
    if (err) {
        fprintf(stderr, "Error initializing libusb: %s\n", libusb_strerror(err));
        return EXIT_FAILURE;
    }

    int rc = EXIT_SUCCESS;
    int found = 0;

    libusb_device **list;
    ssize_t cnt = libusb_get_device_list(NULL, &list);
    if (cnt < 0) {
        fprintf(stderr, "Error getting USB device list: %s\n", libusb_strerror((int)cnt));
        libusb_exit(NULL);
        return EXIT_FAILURE;
    }

    if (all) {
        if (vendor || product || firmware_path || cam_type) {
            fprintf(stderr, "-a must be used alone.\n");
            libusb_free_device_list(list, 1);
            libusb_exit(NULL);
            return usage(argv);
        }

        for (ssize_t i = 0; i < cnt; i++) {
            struct libusb_device_descriptor desc;
            err = libusb_get_device_descriptor(list[i], &desc);
            if (err) {
                fprintf(stderr, "Error getting USB device descriptor: %s\n", libusb_strerror(err));
                continue;
            }

            const struct camera *cam = find_camera(desc.idVendor, desc.idProduct);
            if (!cam) {
                continue;
            }

            found++;
            if (!load_camera(list[i], cam, NULL)) {
                rc = EXIT_FAILURE;
            }
        }

        if (found < 1) {
            fprintf(stderr, "No supported Samsung TV cameras found (looking for 04e8:2059/205c/2061/2065).\n");
            rc = EXIT_FAILURE;
        }
    } else {
        if (!vendor || !product || !firmware_path || !cam_type) {
            libusb_free_device_list(list, 1);
            libusb_exit(NULL);
            return usage(argv);
        }
        if (strcmp(cam_type, "ait") && strcmp(cam_type, "max")) {
            fprintf(stderr, "Invalid camera type '%s'. Must be 'ait' or 'max'.\n", cam_type);
            libusb_free_device_list(list, 1);
            libusb_exit(NULL);
            return usage(argv);
        }

        struct camera manual = {
            .name = "manual",
            .vendor = vendor,
            .product = product,
            .type = !strcmp(cam_type, "max") ? CAM_MAX : CAM_AIT,
            .firmware = firmware_path,
        };

        for (ssize_t i = 0; i < cnt; i++) {
            struct libusb_device_descriptor desc;
            err = libusb_get_device_descriptor(list[i], &desc);
            if (err) {
                continue;
            }
            if (desc.idVendor != vendor || desc.idProduct != product) {
                continue;
            }

            found++;
            if (!load_camera(list[i], &manual, firmware_path)) {
                rc = EXIT_FAILURE;
            }
            break;
        }

        if (found < 1) {
            fprintf(stderr, "Camera %04x:%04x not found.\n", vendor, product);
            rc = EXIT_FAILURE;
        }
    }

    libusb_free_device_list(list, 1);
    libusb_exit(NULL);
    return rc;
}
