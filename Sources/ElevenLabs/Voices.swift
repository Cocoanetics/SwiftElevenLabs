import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// A voice in your account.
public struct Voice: Sendable, Codable, Equatable, Identifiable {
	public let voiceID: String
	public let name: String
	/// `premade`, `cloned`, `generated`, `professional`, …
	public let category: String?
	public let description: String?
	/// Free-form labels such as `accent`, `gender`, `age`, `use_case`.
	public let labels: [String: String]?
	/// A sample of the voice.
	public let previewURL: String?

	public var id: String {
		voiceID
	}

	public init(voiceID: String, name: String, category: String? = nil, description: String? = nil, labels: [String: String]? = nil, previewURL: String? = nil) {
		self.voiceID = voiceID
		self.name = name
		self.category = category
		self.description = description
		self.labels = labels
		self.previewURL = previewURL
	}

	enum CodingKeys: String, CodingKey {
		case voiceID = "voice_id"
		case name
		case category
		case description
		case labels
		case previewURL = "preview_url"
	}
}

/// A voice in the public voice library.
public struct SharedVoice: Sendable, Codable, Equatable, Identifiable {
	/// The owner's public ID; needed to add the voice to your account.
	public let publicOwnerID: String
	public let voiceID: String
	public let name: String
	public let accent: String?
	public let gender: String?
	public let age: String?
	public let descriptive: String?
	public let useCase: String?
	public let category: String?
	public let language: String?
	public let description: String?
	public let previewURL: String?

	public var id: String {
		voiceID
	}

	public init(
		publicOwnerID: String,
		voiceID: String,
		name: String,
		accent: String? = nil,
		gender: String? = nil,
		age: String? = nil,
		descriptive: String? = nil,
		useCase: String? = nil,
		category: String? = nil,
		language: String? = nil,
		description: String? = nil,
		previewURL: String? = nil
	) {
		self.publicOwnerID = publicOwnerID
		self.voiceID = voiceID
		self.name = name
		self.accent = accent
		self.gender = gender
		self.age = age
		self.descriptive = descriptive
		self.useCase = useCase
		self.category = category
		self.language = language
		self.description = description
		self.previewURL = previewURL
	}

	enum CodingKeys: String, CodingKey {
		case publicOwnerID = "public_owner_id"
		case voiceID = "voice_id"
		case name
		case accent
		case gender
		case age
		case descriptive
		case useCase = "use_case"
		case category
		case language
		case description
		case previewURL = "preview_url"
	}
}

/// One page of voice library search results.
public struct SharedVoicePage: Sendable, Codable, Equatable {
	public let voices: [SharedVoice]
	/// Whether another page exists; request it with `page + 1`.
	public let hasMore: Bool

	public init(voices: [SharedVoice], hasMore: Bool) {
		self.voices = voices
		self.hasMore = hasMore
	}

	public init(from decoder: any Decoder) throws {
		let container = try decoder.container(keyedBy: CodingKeys.self)
		voices = try container.decode([SharedVoice].self, forKey: .voices)
		hasMore = try container.decodeIfPresent(Bool.self, forKey: .hasMore) ?? false
	}

	enum CodingKeys: String, CodingKey {
		case voices
		case hasMore = "has_more"
	}
}

/// Filters for a voice library search. `nil` values are not sent.
public struct SharedVoiceQuery: Sendable, Equatable {
	/// Free-text search over name, description and labels.
	public var search: String?
	/// ISO 639-1 language code, e.g. `de`.
	public var language: String?
	public var gender: String?
	public var age: String?
	public var accent: String?
	public var category: String?
	/// 1…100 results per page.
	public var pageSize: Int
	/// The 0-based page.
	public var page: Int

	public init(
		search: String? = nil,
		language: String? = nil,
		gender: String? = nil,
		age: String? = nil,
		accent: String? = nil,
		category: String? = nil,
		pageSize: Int = 30,
		page: Int = 0
	) {
		self.search = search
		self.language = language
		self.gender = gender
		self.age = age
		self.accent = accent
		self.category = category
		self.pageSize = pageSize
		self.page = page
	}

	var queryItems: [URLQueryItem] {
		var items = [
			URLQueryItem(name: "page_size", value: String(min(max(pageSize, 1), 100))),
			URLQueryItem(name: "page", value: String(max(page, 0)))
		]
		let filters: [(String, String?)] = [
			("search", search),
			("language", language),
			("gender", gender),
			("age", age),
			("accent", accent),
			("category", category)
		]
		for (name, value) in filters {
			if let value, !value.isEmpty {
				items.append(URLQueryItem(name: name, value: value))
			}
		}
		return items
	}
}

struct VoicesResponse: Decodable {
	let voices: [Voice]
}

struct AddVoiceBody: Encodable {
	let newName: String

	enum CodingKeys: String, CodingKey {
		case newName = "new_name"
	}
}

struct AddVoiceResponse: Decodable {
	let voiceID: String

	enum CodingKeys: String, CodingKey {
		case voiceID = "voice_id"
	}
}

extension ElevenLabsClient {
	/// The voices in your account (premade, cloned and added library voices).
	///
	/// `GET /v1/voices`
	public func voices() async throws(ElevenLabsError) -> [Voice] {
		try await getJSON(VoicesResponse.self, path: "v1/voices").voices
	}

	/// Searches the public voice library.
	///
	/// `GET /v1/shared-voices`
	public func searchSharedVoices(_ query: SharedVoiceQuery = SharedVoiceQuery()) async throws(ElevenLabsError) -> SharedVoicePage {
		try await getJSON(SharedVoicePage.self, path: "v1/shared-voices", query: query.queryItems)
	}

	/// Adds a voice from the public library to your account and returns its voice ID there.
	///
	/// `POST /v1/voices/add/{public_user_id}/{voice_id}`
	///
	/// - Parameters:
	///   - voiceID: The library voice's ID.
	///   - publicOwnerID: ``SharedVoice/publicOwnerID`` of the voice.
	///   - name: The name it gets in your account.
	@discardableResult
	public func addSharedVoice(voiceID: String, publicOwnerID: String, name: String) async throws(ElevenLabsError) -> String {
		let path = "v1/voices/add/\(try pathComponent(publicOwnerID))/\(try pathComponent(voiceID))"
		var request = try makeRequest(method: "POST", path: path)
		request.setValue("application/json", forHTTPHeaderField: "Content-Type")
		request.httpBody = try jsonBody(AddVoiceBody(newName: name))
		return try decode(AddVoiceResponse.self, from: try await send(request)).voiceID
	}
}
