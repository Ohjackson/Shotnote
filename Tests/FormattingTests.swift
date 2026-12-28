import Foundation
import Testing
import UniformTypeIdentifiers

struct PromptBuilderTests {
    @Test func chatText() {
        #expect(PromptBuilder.chat(comments: ["버튼 크게", "색 변경\n간격도"])
            == "첨부한 캡처를 보고 아래 내용을 수정해 주세요.\n[캡처 1] 버튼 크게\n[캡처 2] 색 변경\n간격도")
    }

    @Test func pathText() {
        #expect(PromptBuilder.paths([("버튼", "/a b/image.png")])
            == "아래 캡처 파일을 보고 내용을 수정해 주세요.\n[캡처 1] 버튼\n파일: `/a b/image.png`")
    }
}

struct TimeTextTests {
    private let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Seoul")!
        return calendar
    }()

    private func date(_ month: Int, _ day: Int, _ hour: Int, _ minute: Int) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: month, day: day, hour: hour, minute: minute))!
    }

    @Test func formats() {
        let now = date(12, 28, 10, 0)
        #expect(TimeText.string(for: date(12, 28, 9, 41), now: now, calendar: calendar) == "오늘 9:41")
        #expect(TimeText.string(for: date(12, 27, 22, 5), now: now, calendar: calendar) == "어제 22:05")
        #expect(TimeText.string(for: date(12, 20, 9, 41), now: now, calendar: calendar) == "12월 20일 9:41")
    }

    @Test func usesCalendarTimeZone() {
        var utc = calendar
        utc.timeZone = TimeZone(identifier: "UTC")!
        let value = date(12, 28, 8, 0)
        #expect(TimeText.string(for: value, now: date(12, 28, 10, 0), calendar: utc) == "어제 23:00")
    }
}

struct ImageCodecTests {
    @Test(arguments: [(UTType.png, "image.png"), (.jpeg, "image.jpg")])
    func keepsBytes(type: UTType, name: String) throws {
        let data = imageData(type)!
        let result = try ImageCodec.normalized(data)
        #expect(result.data == data)
        #expect(result.fileName == name)
    }

    @Test func convertsHEICToJPEG() throws {
        let data = try #require(imageData(.heic))
        let result = try ImageCodec.normalized(data)
        #expect(result.fileName == "image.jpg")
        #expect(result.data.starts(with: [0xFF, 0xD8]))
    }

    @Test func downsamples() throws {
        let image = try #require(ImageCodec.thumbnail(data: imageData()!, maxPixelSize: 8))
        #expect(image.height == 8)
        #expect(image.width == 4)
    }
}
