/*
 * Stand-in for the firmware library that consumes the settings. It calls the
 * getters across a shared-library boundary (through the PLT), which is what
 * lets an LD_PRELOADed shim interpose them, and writes what it got to a state
 * file the tests read: "enc=<n> ipc=<n>".
 */
#include <stdio.h>

#ifndef RENAMED
#define ENC_GETTER _ZN4ubnt7encoder20VideoEncoderSettings11hallwayModeEv
#define IPC_GETTER _ZN4ubnt3ipc8messages13VideoSettings11hallwayModeEv
#else
#define ENC_GETTER _ZN4ubnt7encoder20VideoEncoderSettings13hallwayModeV2Ev
#define IPC_GETTER _ZN4ubnt3ipc8messages13VideoSettings13hallwayModeV2Ev
#endif

int ENC_GETTER(void *self);
int IPC_GETTER(void *self);

void ubnt_app_report(const char *path)
{
    char tmp[256];
    snprintf(tmp, sizeof tmp, "%s.tmp", path);
    FILE *f = fopen(tmp, "w");
    if (!f) return;
    fprintf(f, "enc=%d ipc=%d\n", ENC_GETTER(0), IPC_GETTER(0));
    fclose(f);
    rename(tmp, path);
}
