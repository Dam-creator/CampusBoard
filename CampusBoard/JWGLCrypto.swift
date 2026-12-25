import Foundation
import CommonCrypto

enum JWGLCrypto {
    static func encrypt(_ password:String) throws -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .withoutEscapingSlashes
        let input = try encoder.encode(password)
        let key = Data("qzkj1kjghd=876&*".utf8)
        let capacity = input.count + kCCBlockSizeAES128
        var output = Data(count:capacity)
        var count = 0
        let status = output.withUnsafeMutableBytes { dest in
            input.withUnsafeBytes { src in
                key.withUnsafeBytes { keyBytes in
                    CCCrypt(CCOperation(kCCEncrypt), CCAlgorithm(kCCAlgorithmAES),
                            CCOptions(kCCOptionECBMode | kCCOptionPKCS7Padding),
                            keyBytes.baseAddress,key.count,nil,src.baseAddress,input.count,
                            dest.baseAddress,capacity,&count)
                }
            }
        }
        guard status == kCCSuccess else { throw CocoaError(.coderInvalidValue) }
        return output.prefix(count).base64EncodedData().base64EncodedString()
    }
}
