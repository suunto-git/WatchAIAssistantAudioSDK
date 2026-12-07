#include "OpusControl.h"

#include <opus.h>

// Swift requires a fixed signature for Opus's variadic control function.
int STWatchAIOpusEncoderSetInt(OpusEncoder *encoder, int request, int value) {
    return opus_encoder_ctl(encoder, request, value);
}
