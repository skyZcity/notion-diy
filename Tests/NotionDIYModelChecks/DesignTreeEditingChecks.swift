import Foundation
import NotionDIYCore

func runDesignTreeEditingChecks() throws {
    try checkDesignTreeEditingGroupUngroupDelete()
}

func checkDesignTreeEditingGroupUngroupDelete() throws {
    let pageID = fixedUUID("00000000-0000-0000-0000-00000000ee01")
    let aID = fixedUUID("00000000-0000-0000-0000-00000000ee0a")
    let bID = fixedUUID("00000000-0000-0000-0000-00000000ee0b")
    let cID = fixedUUID("00000000-0000-0000-0000-00000000ee0c")

    var document = DesignDocument(
        id: fixedUUID("00000000-0000-0000-0000-00000000ee0d"),
        pageID: pageID,
        name: "TreeEdit",
        root: DesignNode(
            id: fixedUUID("00000000-0000-0000-0000-00000000ee00"),
            type: .frame,
            name: "Screen",
            x: 0,
            y: 0,
            width: 390,
            height: 844,
            children: [
                DesignNode(id: aID, type: .rect, name: "A", x: 10, y: 20, width: 40, height: 30),
                DesignNode(id: bID, type: .rect, name: "B", x: 60, y: 40, width: 50, height: 40),
                DesignNode(id: cID, type: .text, name: "C", x: 200, y: 200, width: 80, height: 20, text: "hi")
            ]
        )
    )

    switch DesignTreeEditing.groupNodes(ids: [aID, bID], in: &document) {
    case .success(let groupID):
        try check(document.root.children.count == 2, "group should replace A+B with one frame + leave C")
        guard let group = document.root.children.first(where: { $0.id == groupID }) else {
            throw CheckFailure(description: "group node missing")
        }
        try check(group.type == .frame, "group should be frame")
        try check(group.x == 10 && group.y == 20, "group origin should be bounding min")
        try check(group.children.count == 2, "group should contain A and B")
        try check(group.children[0].x == 0 && group.children[0].y == 0, "A should be relative")
        try check(group.children[1].x == 50 && group.children[1].y == 20, "B should be relative")

        switch DesignTreeEditing.ungroupFrame(id: groupID, in: &document) {
        case .success:
            try check(document.root.children.count == 3, "ungroup should restore siblings")
            guard let a = document.root.children.first(where: { $0.id == aID }) else {
                throw CheckFailure(description: "A missing after ungroup")
            }
            try check(a.x == 10 && a.y == 20, "A absolute coords restored")
        case .failure(let error):
            throw CheckFailure(description: "ungroup failed: \(error)")
        }
    case .failure(let error):
        throw CheckFailure(description: "group failed: \(error)")
    }

    switch DesignTreeEditing.removeNodes(ids: [cID], from: &document) {
    case .success:
        try check(document.root.children.contains(where: { $0.id == cID }) == false, "C should be deleted")
    case .failure(let error):
        throw CheckFailure(description: "delete failed: \(error)")
    }

    if case .success = DesignTreeEditing.removeNodes(ids: [document.root.id], from: &document) {
        throw CheckFailure(description: "root must not be removable")
    }
}
