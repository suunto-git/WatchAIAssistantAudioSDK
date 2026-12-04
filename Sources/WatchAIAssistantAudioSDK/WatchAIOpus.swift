import Copus
import Foundation
import WatchAIAssistantAudioInterop

private enum OpusFormat {
    static let sampleRate: Int32 = 16_000
    static let channelCount = 2
    static let inputFrameSamples = Int(sampleRate) * 60 / 1_000
    static let outputFrameDurationMilliseconds = 20
    static let outputFrameSamples = Int(sampleRate) * outputFrameDurationMilliseconds / 1_000
    static let maximumPacketBytes = 1_275
    static let bytesPerSample = MemoryLayout<Int16>.size
}

public final class STWatchAIOpusDecoder {
    private let decoder: OpaquePointer

    private init(decoder: OpaquePointer) {
        self.decoder = decoder
    }

    deinit {
        opus_decoder_destroy(decoder)
    }

    public static func make() -> STWatchAIOpusDecoder? {
        guard let decoder = opus_decoder_create(OpusFormat.sampleRate, Int32(OpusFormat.channelCount), nil) else {
            return nil
        }
        return STWatchAIOpusDecoder(decoder: decoder)
    }

    public func decode(_ packet: Data?) -> Data? {
        let frameSamples = Int32(OpusFormat.inputFrameSamples)
        var stereo = [Int16](repeating: 0, count: OpusFormat.inputFrameSamples * OpusFormat.channelCount)
        let decodedSamples: Int32
        if let packet {
            guard !packet.isEmpty, packet.count <= OpusFormat.maximumPacketBytes else { return nil }
            let length = Int32(packet.count)
            decodedSamples = packet.withUnsafeBytes { bytes in
                guard let input = bytes.bindMemory(to: UInt8.self).baseAddress,
                      opus_packet_get_nb_samples(input, length, OpusFormat.sampleRate) == frameSamples else {
                    return OPUS_INVALID_PACKET
                }
                return opus_decode(decoder, input, length, &stereo, frameSamples, 0)
            }
        } else {
            decodedSamples = opus_decode(decoder, nil, 0, &stereo, frameSamples, 0)
        }
        guard decodedSamples >= 0 else { return nil }

        let channels = OpusFormat.channelCount
        for index in 0..<Int(decodedSamples) {
            let left = Int(stereo[index * channels])
            let right = Int(stereo[index * channels + 1])
            stereo[index] = Int16((left + right) / channels).littleEndian
        }
        return stereo.withUnsafeBytes { bytes in
            Data(bytes.prefix(Int(decodedSamples) * OpusFormat.bytesPerSample))
        }
    }
}

public final class STWatchAIOpusEncoder {
    public init() {}

    public static func frameDurationMilliseconds() -> Int {
        OpusFormat.outputFrameDurationMilliseconds
    }

    public static func encodeMonoPCM(_ pcm: Data) -> [Data]? {
        let bytesPerSample = OpusFormat.bytesPerSample
        guard !pcm.isEmpty, pcm.count.isMultiple(of: bytesPerSample) else { return nil }
        let channels = OpusFormat.channelCount
        guard let encoder = opus_encoder_create(OpusFormat.sampleRate, Int32(channels), OPUS_APPLICATION_VOIP, nil) else {
            return nil
        }
        defer { opus_encoder_destroy(encoder) }

        _ = STWatchAIOpusEncoderSetInt(encoder, OPUS_SET_BITRATE_REQUEST, 24_000)
        _ = STWatchAIOpusEncoderSetInt(encoder, OPUS_SET_VBR_REQUEST, 0)
        _ = STWatchAIOpusEncoderSetInt(encoder, OPUS_SET_FORCE_CHANNELS_REQUEST, Int32(channels))

        let samples = pcm.count / bytesPerSample
        let frameSamples = OpusFormat.outputFrameSamples
        var packets: [Data] = []
        let maximumPacketBytes = OpusFormat.maximumPacketBytes
        var encoded = [UInt8](repeating: 0, count: maximumPacketBytes)
        return pcm.withUnsafeBytes { (input: UnsafeRawBufferPointer) -> [Data]? in
            for offset in stride(from: 0, to: samples, by: frameSamples) {
                var stereo = [Int16](repeating: 0, count: frameSamples * channels)
                for index in 0..<min(frameSamples, samples - offset) {
                    let byteIndex = (offset + index) * bytesPerSample
                    let sample = Int16(bitPattern: UInt16(input[byteIndex]) | (UInt16(input[byteIndex + 1]) << 8))
                    stereo[index * channels] = sample
                    stereo[index * channels + 1] = sample
                }
                let length = opus_encode(encoder, stereo, Int32(frameSamples), &encoded, Int32(maximumPacketBytes))
                if length < 0 { return nil }
                packets.append(Data(encoded.prefix(Int(length))))
            }
            return packets
        }
    }
}
