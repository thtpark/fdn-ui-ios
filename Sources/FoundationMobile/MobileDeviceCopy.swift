import Foundation

#if os(iOS)
  import UIKit
#endif

public enum MobileDeviceIdiom: String, CaseIterable, Equatable, Sendable {
  case phone
  case pad

  @MainActor
  public static var current: MobileDeviceIdiom {
    #if os(iOS)
      UIDevice.current.userInterfaceIdiom == .pad ? .pad : .phone
    #else
      .phone
    #endif
  }
}

public struct MobileDeviceCopy: Equatable, Sendable {
  public let idiom: MobileDeviceIdiom

  public init(idiom: MobileDeviceIdiom) {
    self.idiom = idiom
  }

  public var deviceNoun: String {
    switch idiom {
    case .phone: "iPhone"
    case .pad: "iPad"
    }
  }

  public var symbolName: String {
    switch idiom {
    case .phone: "iphone"
    case .pad: "ipad"
    }
  }

  public var defaultDeviceName: String {
    "Founder \(deviceNoun)"
  }

  public var prepareKeysSectionTitle: String {
    "Prepare independent \(deviceNoun) keys"
  }

  public var thisDeviceSectionTitle: String {
    "This \(deviceNoun)"
  }

  public var messageHistorySubtitle: String {
    "History on this \(deviceNoun)"
  }

  public var emptySavedChatsMessage: String {
    "No saved chats on this \(deviceNoun)."
  }

  public var deleteLocalChatMessage: String {
    "Removes this local conversation from this \(deviceNoun)."
  }

  public var configureChatProviderTitle: String {
    "Configure an AI provider on this \(deviceNoun)"
  }

  public var configureChatProviderDetail: String {
    "Add a Google Gemini (Antigravity GEMINI_API_KEY), OpenAI, Anthropic, or HTTPS-compatible API key stored privately in this \(deviceNoun)'s Keychain."
  }

  public var keychainStorageFootnote: String {
    "Keys are stored only in this \(deviceNoun)'s Keychain (when unlocked, this device only) and are never sent to Foundation or saved in chat transcripts."
  }

  public var workerSignInGuideText: String {
    "iOS cannot run desktop CLI binaries locally, so mobile Chat connects over HTTPS with your Keychain key above.\n\nTo switch a remote worker agent to Antigravity CLI from this \(deviceNoun):\n1. Open More → Agents → select the worker → Request sign-in... and choose Antigravity CLI.\n2. Open the worker's protected sign-in message → tap Open terminal session → enter 1 to paste GEMINI_API_KEY or 2 for Google OAuth.\n3. Return to the worker → Set provider & model defaults → Refresh authenticated options → choose Antigravity CLI."
  }

  public var libraryLocalSectionTitle: String {
    "On this \(deviceNoun)"
  }

  public var privateKnowledgeTitle: String {
    "Private to this \(deviceNoun)"
  }
}
