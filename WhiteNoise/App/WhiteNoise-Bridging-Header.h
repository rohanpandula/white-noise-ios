#ifndef WHITE_NOISE_ATOMIC_FLOAT_H
#define WHITE_NOISE_ATOMIC_FLOAT_H

#include <stdint.h>

static inline void wn_atomic_uint32_store(uint32_t *target, uint32_t value) {
    __atomic_store_n(target, value, __ATOMIC_RELAXED);
}

static inline uint32_t wn_atomic_uint32_load(const uint32_t *target) {
    return __atomic_load_n(target, __ATOMIC_RELAXED);
}

#endif
