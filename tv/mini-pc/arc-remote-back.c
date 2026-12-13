#include <fcntl.h>
#include <linux/input.h>
#include <stdint.h>
#include <string.h>
#include <sys/ioctl.h>
#include <unistd.h>

int main(int argc, char **argv)
{
    if (argc != 2) return 1;
    int fd = open(argv[1], O_RDWR | O_CLOEXEC);
    if (fd < 0) return 1;
    struct input_id id;
    struct input_keymap_entry key = { .len = 4 };
    const uint32_t usage = 0x00090002;
    memcpy(key.scancode, &usage, sizeof(usage));
    int changed = !ioctl(fd, EVIOCGID, &id) &&
                  id.vendor == 0x2420 && id.product == 0x0130 &&
                  !ioctl(fd, EVIOCGKEYCODE_V2, &key) && key.keycode == BTN_RIGHT;
    if (changed) {
        key.keycode = BTN_SIDE;
        changed = !ioctl(fd, EVIOCSKEYCODE_V2, &key) &&
                  !ioctl(fd, EVIOCGKEYCODE_V2, &key) && key.keycode == BTN_SIDE;
    }
    close(fd);
    return changed ? 0 : 1;
}
