/*
 * Stand-in for the firmware library that implements the encoder settings
 * getters. Stock firmware answers "hallway" (portrait) mode = 1. Built twice:
 * normally, and with -DRENAMED to mimic a firmware update that changed the
 * mangled names (so the add-on's symbol check must warn).
 */
#ifndef RENAMED
#define ENC_GETTER _ZN4ubnt7encoder20VideoEncoderSettings11hallwayModeEv
#define IPC_GETTER _ZN4ubnt3ipc8messages13VideoSettings11hallwayModeEv
#else
#define ENC_GETTER _ZN4ubnt7encoder20VideoEncoderSettings13hallwayModeV2Ev
#define IPC_GETTER _ZN4ubnt3ipc8messages13VideoSettings13hallwayModeV2Ev
#endif

int ENC_GETTER(void *self) { (void)self; return 1; }
int IPC_GETTER(void *self) { (void)self; return 1; }
