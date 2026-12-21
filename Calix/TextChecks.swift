#if DEBUG
import PDFKit

enum TextChecks{
    // Minimal in-memory EPUB in deliberately reversed spine order, plus a two-paragraph DOCX.
    static let novel="UEsDBBQAAAAIAAAAIVpJQjJJPwAAAFYAAAAWAAAATUVUQS1JTkYvY29udGFpbmVyLnhtbLNJzs8rSczMSy2ysynKzy9Jy8xJLUYwFdJKc3J0CxJLMmyVXANCnfQLEpOzE9NT9fIL0pT07Wz0kfToI4wCAFBLAwQUAAAACAAAACFacyYiMoUAAAD8AAAAEAAAAEVQVUIvcGFja2FnZS5vcGaVj0EOwjAMBL8SReKEwKjnpK/gA1brUosmsVJLpL8nLSBAnLiud2e9TrC74oVaFzDyQLO2jpWC4d7bFMmaMdPg7ZmKAkfN6VhGDZM1gXrGgy5C3qLIxB0qpwjbeV+qBT5QektfKMGsu+bU/EWD94+zcKQHv0JrxYZeW+BHXWes6WcGXpPvUEsDBBQAAAAIAAAAIVryEY8kVgAAAGYAAAAVAAAARVBVQi9UZXh0L2ludHJvLnhodG1ss8koyc2xs8lITUyxsynJLMlJtfPLL1EoyyzOTMpJtdGHCNnoQxQk5adUAhUb2b1e3vFm5wqgsJGdTYGdY15+SUZqkUJyRmJBSWqRjX4BUAdErT7YfABQSwMEFAAAAAgAAAAhWgjDfetXAAAAZgAAABYAAABFUFVCL1RleHQvcGFydCAyLnhodG1ss8koyc2xs0nKT6m0s8kwtPMvSy0qy0wtt9EHcmwK7MJSiwtSixRcA0KdbPQL7GyKk4syC0rs/PJLFMoyizOTclJt9KFiQNVv2xa8XrgArFAfYqQ+2HwAUEsBAhQAFAAAAAgAAAAhWklCMkk/AAAAVgAAABYAAAAAAAAAAAAAAIABAAAAAE1FVEEtSU5GL2NvbnRhaW5lci54bWxQSwECFAAUAAAACAAAACFacyYiMoUAAAD8AAAAEAAAAAAAAAAAAAAAgAFzAAAARVBVQi9wYWNrYWdlLm9wZlBLAQIUABQAAAAIAAAAIVryEY8kVgAAAGYAAAAVAAAAAAAAAAAAAACAASYBAABFUFVCL1RleHQvaW50cm8ueGh0bWxQSwECFAAUAAAACAAAACFaCMN961cAAABmAAAAFgAAAAAAAAAAAAAAgAGvAQAARVBVQi9UZXh0L3BhcnQgMi54aHRtbFBLBQYAAAAABAAEAAkBAAA6AgAAAAA="
    static let article="UEsDBBQAAAAIAAAAIVpQRE2SXAAAAJYAAAARAAAAd29yZC9kb2N1bWVudC54bWyzKbdKyU8uzU3NK1GoyM3JK7Yqt1UqLcqzKs8vSlGysym3SspPqQTRBSCiCESU2Dkn5mRWKIQDlSiEpBaX2OiDBEFkEZgsQFf/evOO12t2KBhhUagPs0Ef4RI7AFBLAQIUABQAAAAIAAAAIVpQRE2SXAAAAJYAAAARAAAAAAAAAAAAAACAAQAAAAB3b3JkL2RvY3VtZW50LnhtbFBLBQYAAAAAAQABAD8AAACLAAAAAAA="
    static func example()throws->ReaderBytes{
        guard let bytes=Data(base64Encoded:novel) else{throw StudioIssue.invalid}
        var sample=ReaderBytes(data:bytes,title:"학습 노트")
        sample.bound=try BoundText.bind(bytes,format:"epub",title:"학습 노트")
        return sample
    }
    static func test()throws{
        let book=try example()
        let doc=try book.document()
        let page=doc.page(at:0)?.string ?? ""
        guard doc.pageCount==2,page.contains("Vesper EPUB"),!page.contains("Not visible"),
              doc.outlineRoot?.numberOfChildren==2,doc.page(at:1)?.string?.contains("Another chapter")==true,
              let bytes=Data(base64Encoded:article) else{throw StudioChecks.Failure.failed("EPUB spine")}
        let word=try TextChapter.parse(bytes,format:"docx",name:"A")
        guard word.count==1,word[0].paragraphs==["Calix Word Test","본문 2"] else{throw StudioChecks.Failure.failed("DOCX text")}
        let txt=Data(String(repeating:"단락을 확인합니다. Learning by example.\n",count:200).utf8)
        let laid=try BoundText.bind(txt,format:"txt",title:"Text")
        guard laid.leaves.count>2,let anchor=laid.anchor(page:2),laid.page(for:anchor)==2 else{throw StudioChecks.Failure.failed("Text anchor")}
        guard (try? BookContainer.path("../../bad",from:"EPUB"))==nil,
              (try? BookContainer.path("file:///doc"))==nil,
              (try? BookContainer(Data(bytes.dropLast())))==nil else{throw StudioChecks.Failure.failed("Container bounds")}
        let sample=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString).appendingPathExtension("docx")
        let moved=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString).appendingPathExtension("docx")
        defer{try? FileManager.default.removeItem(at:sample);try? FileManager.default.removeItem(at:moved)}
        try bytes.write(to:sample)
        let fingerprint=try ReaderBytes.read(sample).hash
        try FileManager.default.moveItem(at:sample,to:moved)
        let restored=try ReaderBytes.read(moved,matching:fingerprint)
        try book.data.write(to:sample)
        guard restored.hash==fingerprint,(try? ReaderBytes.read(sample,matching:fingerprint))==nil else{throw StudioChecks.Failure.failed("Relinked text identity")}
    }
}
#endif
