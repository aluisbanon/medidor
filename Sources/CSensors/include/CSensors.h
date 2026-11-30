#ifndef CSENSORS_H
#define CSENSORS_H

// Lectura de sensores de Apple Silicon: SMC (temperaturas y ventiladores) y HID (temperaturas).
// Son interfaces no documentadas por Apple; todo es de solo lectura y no necesita permisos.

int smc_open(void);
void smc_close(void);
int smc_key_count(void);
/// Escribe en out (5 bytes) la clave número index. Devuelve 0 si va bien.
int smc_key_at(int index, char out[5]);
/// Lee una clave y la convierte a número. type (5 bytes) recibe el tipo de dato. Devuelve 0 si va bien.
int smc_read(const char *key, double *value, char type[5]);

/// Temperaturas de los sensores HID. names es un búfer plano de max * nameLen bytes.
/// Devuelve cuántos ha rellenado (hasta max).
int hid_temperatures(char *names, int nameLen, double *values, int max);

#endif
