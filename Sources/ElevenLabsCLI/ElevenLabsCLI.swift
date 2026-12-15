import ArgumentParser
import ElevenLabs
import Foundation

@main
struct ElevenLabsCLI: AsyncParsableCommand {
	static let configuration = CommandConfiguration(
		commandName: "elevenlabs",
		abstract: "Text to speech, speech to text, voices and usage from the ElevenLabs API.",
		discussion: "Reads the API key from the ELEVENLABS_API_KEY environment variable.",
		version: elevenLabsVersion,
		subcommands: [TTSCommand.self, STTCommand.self, VoicesCommand.self, UsageCommand.self]
	)
}

/// Options every API command shares.
struct GlobalOptions: ParsableArguments {
	@Flag(help: "Print the result (or the error) as JSON.")
	var json = false

	/// A client for the key in `ELEVENLABS_API_KEY`.
	func makeClient() throws -> ElevenLabsClient {
		let key = ProcessInfo.processInfo.environment["ELEVENLABS_API_KEY"]?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""

		guard !key.isEmpty else {
			throw CLIError(code: "missing_api_key", message: "Set the ELEVENLABS_API_KEY environment variable to your ElevenLabs API key.")
		}

		return ElevenLabsClient(apiKey: key)
	}

	/// Runs `body`, printing a failure as JSON on stdout when `--json` is set and
	/// as a plain message on stderr otherwise. Either way the exit status is 1.
	func run(_ body: () async throws -> Void) async throws {
		do {
			try await body()
		} catch let error as ElevenLabsError {
			try fail(CLIError(error))
		} catch let error as CLIError {
			try fail(error)
		}
	}

	private func fail(_ error: CLIError) throws -> Never {
		if json {
			try printJSON(["error": error])
		} else {
			FileHandle.standardError.write(Data("Error: \(error.message)\n".utf8))
		}
		throw ExitCode.failure
	}
}

/// A failure the CLI reports to the user.
struct CLIError: Error, Encodable, CustomStringConvertible {
	let code: String
	let message: String
	var status: Int?
	var requestID: String?

	init(code: String, message: String) {
		self.code = code
		self.message = message
	}

	init(_ error: ElevenLabsError) {
		switch error {
		case .missingAPIKey: code = "missing_api_key"
		case .http(_, let apiCode, _, _): code = apiCode ?? "http_error"
		case .rateLimited: code = "rate_limited"
		case .transport: code = "transport_error"
		case .decoding: code = "decoding_error"
		case .cancelled: code = "cancelled"
		case .invalidRequest: code = "invalid_request"
		}
		message = error.errorDescription ?? String(describing: error)
		status = error.statusCode
		requestID = error.requestID
	}

	var description: String {
		message
	}

	enum CodingKeys: String, CodingKey {
		case code
		case message
		case status
		case requestID = "request_id"
	}
}

/// Prints `value` as pretty, key-sorted JSON on stdout.
func printJSON(_ value: some Encodable) throws {
	let encoder = JSONEncoder()
	encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
	let data = try encoder.encode(value)
	print(String(bytes: data, encoding: .utf8) ?? "")
}
