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

	/// Parses and runs the command like `AsyncParsableCommand.main()`, except that a
	/// parsing or validation failure is printed as the JSON error envelope when
	/// `--json` is on the command line, so scripts can decode every failure.
	static func main() async {
		do {
			var command = try parseAsRoot()
			if var asyncCommand = command as? AsyncParsableCommand {
				try await asyncCommand.run()
			} else {
				try command.run()
			}
		} catch {
			if !(error is ExitCode), exitCode(for: error) != .success, wantsJSON(CommandLine.arguments.dropFirst()) {
				let failure = CLIError(code: "invalid_arguments", message: message(for: error))
				try? printJSON(["error": failure])
				Self.exit(withError: ExitCode(exitCode(for: error).rawValue))
			}
			Self.exit(withError: error)
		}
	}

	/// Whether `--json` appears among the options (before a `--` terminator).
	static func wantsJSON(_ arguments: ArraySlice<String>) -> Bool {
		arguments.prefix { $0 != "--" }.contains("--json")
	}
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
