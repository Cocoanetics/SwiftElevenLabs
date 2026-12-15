import Foundation

/// Wraps the headerless PCM the API returns for `pcm_*` formats in a WAV container.
public enum WAV {
	/// Returns a RIFF/WAVE file containing `pcm`.
	///
	/// - Parameters:
	///   - pcm: Signed 16-bit little-endian samples, as returned for `pcm_*` output formats.
	///   - sampleRate: The sample rate in Hz, e.g. ``OutputFormat/sampleRate`` of the request.
	///   - channels: The channel count; ElevenLabs speech is mono.
	public static func data(pcm: Data, sampleRate: Int, channels: Int = 1) -> Data {
		let bitsPerSample = 16
		let blockAlign = channels * bitsPerSample / 8
		let byteRate = sampleRate * blockAlign

		var header = Data()
		header.reserveCapacity(44)
		header.append(contentsOf: Array("RIFF".utf8))
		header.appendLittleEndian(UInt32(clamping: 36 + pcm.count))
		header.append(contentsOf: Array("WAVE".utf8))
		header.append(contentsOf: Array("fmt ".utf8))
		header.appendLittleEndian(UInt32(16))
		header.appendLittleEndian(UInt16(1))
		header.appendLittleEndian(UInt16(clamping: channels))
		header.appendLittleEndian(UInt32(clamping: sampleRate))
		header.appendLittleEndian(UInt32(clamping: byteRate))
		header.appendLittleEndian(UInt16(clamping: blockAlign))
		header.appendLittleEndian(UInt16(bitsPerSample))
		header.append(contentsOf: Array("data".utf8))
		header.appendLittleEndian(UInt32(clamping: pcm.count))

		return header + pcm
	}
}

private extension Data {
	mutating func appendLittleEndian<T: FixedWidthInteger>(_ value: T) {
		Swift.withUnsafeBytes(of: value.littleEndian) { append(contentsOf: $0) }
	}
}
