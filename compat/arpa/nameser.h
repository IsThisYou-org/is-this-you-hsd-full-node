#ifndef _ARPA_NAMESER_COMPAT_H_
#define _ARPA_NAMESER_COMPAT_H_

/*
 * Alpine musl does not ship <arpa/nameser.h>.
 * These are the BIND byte-order macros the C sources include.
 */
#include <stdint.h>

#define NS_INT16SZ 2
#define NS_INT32SZ 4

#define GETSHORT(s, cp) do { \
    const unsigned char *_ns_t = (const unsigned char *)(cp); \
    (s) = ((uint16_t)_ns_t[0] << 8) | (uint16_t)_ns_t[1]; \
    (cp) += NS_INT16SZ; \
} while (0)

#define PUTSHORT(s, cp) do { \
    uint16_t _ns_s = (uint16_t)(s); \
    unsigned char *_ns_t = (unsigned char *)(cp); \
    _ns_t[0] = (unsigned char)(_ns_s >> 8); \
    _ns_t[1] = (unsigned char)_ns_s; \
    (cp) += NS_INT16SZ; \
} while (0)

#define GETLONG(l, cp) do { \
    const unsigned char *_ns_t = (const unsigned char *)(cp); \
    (l) = ((uint32_t)_ns_t[0] << 24) | ((uint32_t)_ns_t[1] << 16) \
        | ((uint32_t)_ns_t[2] << 8) | (uint32_t)_ns_t[3]; \
    (cp) += NS_INT32SZ; \
} while (0)

#define PUTLONG(l, cp) do { \
    uint32_t _ns_l = (uint32_t)(l); \
    unsigned char *_ns_t = (unsigned char *)(cp); \
    _ns_t[0] = (unsigned char)(_ns_l >> 24); \
    _ns_t[1] = (unsigned char)(_ns_l >> 16); \
    _ns_t[2] = (unsigned char)(_ns_l >> 8); \
    _ns_t[3] = (unsigned char)_ns_l; \
    (cp) += NS_INT32SZ; \
} while (0)

#endif
