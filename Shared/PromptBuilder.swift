enum PromptBuilder {
    static func chat(comments: [String]) -> String {
        (["첨부한 캡처를 보고 아래 내용을 수정해 주세요."]
            + comments.enumerated().map { "[캡처 \($0.offset + 1)] \($0.element)" })
            .joined(separator: "\n")
    }

    static func paths(_ items: [(comment: String, path: String)]) -> String {
        (["아래 캡처 파일을 보고 내용을 수정해 주세요."]
            + items.enumerated().map { "[캡처 \($0.offset + 1)] \($0.element.comment)\n파일: `\($0.element.path)`" })
            .joined(separator: "\n")
    }
}
