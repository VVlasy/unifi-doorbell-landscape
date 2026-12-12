/* Fake long-running firmware daemon (ubnt_ispserver): logs each start, then
 * waits for a signal. Lets the tests count restarts. */
#include <stdio.h>
#include <string.h>
#include <unistd.h>

int main(int argc, char **argv)
{
    (void)argc;
    const char *name = strrchr(argv[0], '/') ? strrchr(argv[0], '/') + 1 : argv[0];
    char path[128];
    snprintf(path, sizeof path, "/tmp/%s.starts", name);
    FILE *f = fopen(path, "a");
    if (f) { fprintf(f, "%d\n", (int)getpid()); fclose(f); }
    for (;;) pause();
}
