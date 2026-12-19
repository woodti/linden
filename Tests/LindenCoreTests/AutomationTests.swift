import Foundation
import Testing

@testable import LindenCore

@Test func commandBatchRoundtrip() throws {
  let base = MindMap(Topic("Weekend"))
  let batch = """
    [{"op":"add","parent":"root","alias":"a","title":"Walk"},
     {"op":"add","parent":"a","alias":"b","title":"Train"},
     {"op":"move","id":"b","parent":"root"},
     {"op":"rename","id":"b","title":"Ride"},
     {"op":"reorder","id":"b","by":-1},
     {"op":"layout","oneSided":true}]
    """
  let next = try MapCommand.applying(Data(batch.utf8), to: base)
  #expect(base.root.count == 1)
  #expect(next.root.children.map(\.title) == ["Ride", "Walk"])
  #expect(next.oneSided && next.id == base.id)
  #expect(try MapFile.decode(JSONEncoder().encode(next)) == next)
  let copy = try MapFile.decode(Data(next.root.markdown().utf8), outlineTitle: "Plan")
  #expect(copy.root.markdown() == next.root.markdown())
}

@Test func commandFailureIsAtomic() throws {
  let original = MindMap(Topic("Weekend"))
  for op in [
    #"{"op":"add","parent":"root","alias":"a","title":"Duplicate"}"#,
    #"{"op":"move","id":"a","parent":"a"}"#,
    #"{"op":"remove","id":"root"}"#,
    #"{"op":"remove","id":"a","unexpected":true}"#,
    #"{"op":"rename","id":"missing","title":"X"}"#,
  ] {
    let batch = #"[{"op":"add","parent":"root","alias":"a","title":"Walk"},\#(op)]"#
    #expect(throws: MapCommand.Invalid.self) {
      try MapCommand.applying(Data(batch.utf8), to: original)
    }
    #expect(original.root.count == 1)
  }
}
