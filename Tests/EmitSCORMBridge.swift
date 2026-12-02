import Foundation

@main
struct EmitSCORMBridge {
    static func main() {
        print(SCORMBridgeScript.make(initialStoreJSON: "{}"))
    }
}
