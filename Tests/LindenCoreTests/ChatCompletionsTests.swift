import Foundation
import Testing

@testable import LindenCore

@Test func dotenv() {
  func value(_ s: String) -> String? { ChatCompletions.dotenvValue(s, named: "DEEPSEEK_API_KEY") }
  #expect(
    value(
      "# DEEPSEEK_API_KEY=ignored\nexport DEEPSEEK_API_KEY='example' # comment") == "example")
  #expect(value("DEEPSEEK_API_KEY = sample # notes") == "sample")
  #expect(value("DEEPSEEK_API_KEY=") == nil)
  #expect(value("DEEPSEEK_API_KEY_OTHER=other") == nil)
}

@Test func remoteRequestScope() throws {
  let endpoint = try ChatEndpoint("https://api.deepseek.com")
  let client = ChatCompletions(endpoint: endpoint, key: "fictional-key", model: "deepseek-flash")
  let req = try client.request(topic: "虚构旅行主题")
  #expect(req.url?.absoluteString == "https://api.deepseek.com/chat/completions")
  let bytes = try #require(req.httpBody)
  #expect(!String(decoding: bytes, as: UTF8.self).contains("fictional-key"))
  let body = try #require(JSONSerialization.jsonObject(with: bytes) as? [String: Any])
  let messages = try #require(body["messages"] as? [[String: String]])
  #expect(messages.count == 2)
  #expect(messages.last?["content"] == "虚构旅行主题")
  #expect(body["model"] as? String == "deepseek-flash")
  let check = try client.request(topic: nil)
  #expect(check.httpMethod == "GET")
  #expect(check.httpBody == nil)
  #expect(check.url?.path == "/models")
  #expect(throws: ServiceError.missingKey) {
    try ChatCompletions(endpoint: endpoint, key: "abc\nxyz", model: "deepseek-v4-pro").request(
      topic: "示例")
  }
}

@Test func responseFiltering() throws {
  let content = #"{"titles":[" 美食 ","美食","住宿","隐含\n分支","景点",""]}"#
  let data = try JSONSerialization.data(withJSONObject: [
    "choices": [["message": ["content": content]]]
  ])
  #expect(try ChatCompletions.parse(data, excluding: ["住宿"]) == ["美食", "景点"])
  #expect(throws: ServiceError.invalid) { try ChatCompletions.parse(Data(), excluding: []) }
  #expect(throws: ServiceError.denied) { try ChatCompletions.validate(401) }
  #expect(throws: ServiceError.balance) { try ChatCompletions.validate(402) }
  #expect(throws: ServiceError.busy) { try ChatCompletions.validate(429) }
}

@Test func compatibleAPI() throws {
  let endpoint = try ChatEndpoint("https://EXAMPLE.org:8443/gateway/v1/chat/completions/")
  #expect(endpoint.models.absoluteString == "https://example.org:8443/gateway/v1/models")
  let client = ChatCompletions(endpoint: endpoint, key: "fake-token", model: "custom/example:8b")
  let req = try client.request(topic: "周末计划")
  #expect(req.httpMethod == "POST")
  #expect(req.url?.absoluteString == "https://example.org:8443/gateway/v1/chat/completions")
  #expect(req.value(forHTTPHeaderField: "Authorization") == "Bearer fake-token")
  let bytes = try #require(req.httpBody)
  let body = try #require(JSONSerialization.jsonObject(with: bytes) as? [String: Any])
  #expect(Set(body.keys) == ["messages", "model"])
  #expect(body["model"] as? String == "custom/example:8b")
  #expect(
    try ChatEndpoint("https://api.openai.com/").chat.absoluteString
      == "https://api.openai.com/v1/chat/completions")
  #expect(try ChatEndpoint("https://api.openai.com/v1").environmentName == "OPENAI_API_KEY")
  for address in [
    "https://example.org/chat/completions", "https://host.test/v2/", "https://api.deepseek.com",
    "http://127.0.0.1:1234/v1", "http://[::1]:11434/v1",
  ] {
    let normalized = try ChatEndpoint(address)
    #expect(try ChatEndpoint(normalized.address) == normalized)
  }
}

@Test func addressValidation() throws {
  for address in [
    "", "http://host.test/v1", "http://localhost.invalid/v1", "https://key:secret@host.test",
    "https://host.test/v1?key=foo", "https://host.test:70000", "https://host.test/../v1",
    "https://host.test/v1#abc",
  ] {
    #expect(throws: ServiceError.address) { try ChatEndpoint(address) }
  }
  let local = try ChatEndpoint("http://localhost:1234/v1")
  let request = try ChatCompletions(endpoint: local, key: "", model: "example").request(topic: "示例")
  #expect(request.value(forHTTPHeaderField: "Authorization") == nil)
  let remote = try ChatEndpoint("https://example.org/v1")
  #expect(throws: ServiceError.missingKey) {
    try ChatCompletions(endpoint: remote, key: "", model: "foo").request(topic: "示例")
  }
  #expect(remote.environmentName == nil)
  #expect(try ChatEndpoint("https://api.openai.com.example.org/v1").environmentName == nil)
  #expect(try ChatEndpoint("https://api.deepseek.com/custom").environmentName == nil)
  #expect(try ChatEndpoint("https://example.org/v2").credentialService != remote.credentialService)
}

@Test func multipleOutputFormats() throws {
  for content in [
    "\u{60}\u{60}\u{60}json\n{\"titles\":[\"散步\",\"阅读\"]}\n\u{60}\u{60}\u{60}", "[\"散步\",\"阅读\"]",
    "- 散步\n- 阅读",
  ] {
    let data = try JSONSerialization.data(withJSONObject: [
      "choices": [["message": ["content": content]]]
    ])
    #expect(try ChatCompletions.parse(data, excluding: []) == ["散步", "阅读"])
  }
}
