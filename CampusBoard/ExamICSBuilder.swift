import Foundation

enum ExamICSBuilder {
    private static func escape(_ text:String) -> String {
        text.replacingOccurrences(of:"\\",with:"\\\\").replacingOccurrences(of:"\r\n",with:"\n")
            .replacingOccurrences(of:"\r",with:"\n").replacingOccurrences(of:"\n",with:"\\n")
            .replacingOccurrences(of:",",with:"\\,").replacingOccurrences(of:";",with:"\\;")
    }

    private static func fold(_ line:String) -> String {
        var result = "", length = 0
        for scalar in line.unicodeScalars {
            let size = scalar.utf8.count
            if length + size > 75 { result += "\r\n "; length = 1 }
            result.unicodeScalars.append(scalar); length += size
        }
        return result
    }

    static func build(_ exams:[Exam],now:Date = .now) -> String {
        let utc = ISO8601DateFormatter().string(from:now).replacingOccurrences(of:"-",with:"").replacingOccurrences(of:":",with:"")
        var lines = ["BEGIN:VCALENDAR","VERSION:2.0","PRODID:-//CampusBoard//BUPT Exams//ZH","CALSCALE:GREGORIAN",
                     "BEGIN:VTIMEZONE","TZID:Asia/Shanghai","BEGIN:STANDARD","DTSTART:19920101T000000",
                     "TZOFFSETFROM:+0800","TZOFFSETTO:+0800","TZNAME:CST","END:STANDARD","END:VTIMEZONE"]
        for exam in exams {
            guard let start = exam.start, let end = exam.end else { continue }
            let pattern = "yyyyMMdd'T'HHmmss"
            lines += ["BEGIN:VEVENT","UID:\(exam.id.uuidString)@campusboard","DTSTAMP:\(utc)",
                      "DTSTART;TZID=Asia/Shanghai:" + CampusTime.format(start,pattern),
                      "DTEND;TZID=Asia/Shanghai:" + CampusTime.format(end,pattern),
                      "SUMMARY:" + escape(exam.name + " 考试"),"LOCATION:" + escape(exam.place),
                      "DESCRIPTION:" + escape(exam.details),"END:VEVENT"]
        }
        return (lines + ["END:VCALENDAR"]).map(fold).joined(separator:"\r\n") + "\r\n"
    }

    static func write(_ exams:[Exam]) throws -> URL {
        let url = URL.temporaryDirectory.appendingPathComponent("北邮考试-\(UUID().uuidString).ics")
        try Data(build(exams).utf8).write(to:url,options:[.atomic,.completeFileProtection])
        return url
    }
}
