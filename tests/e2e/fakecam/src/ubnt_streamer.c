/*
 * Fake /bin/ubnt_streamer. Its own binary does NOT contain the hooked names:
 * like on real G6O hardware they only live in the shared libraries it maps.
 * Logs each start, then reports the effective hallway mode once a second
 * until SIGTERM (default action: exit).
 */
#include <stdio.h>
#include <unistd.h>

void ubnt_app_report(const char *path);

int main(void)
{
    FILE *f = fopen("/tmp/ubnt_streamer.starts", "a");
    if (f) { fprintf(f, "%d\n", (int)getpid()); fclose(f); }
    for (;;) {
        ubnt_app_report("/tmp/ubnt_streamer.state");
        sleep(1);
    }
}
