import CoreGraphics

struct WindowGuard {
    let id: UInt32
    let pid: Int32
    let frame: CGRect

    func permits(
        id: UInt32, pid: Int32, frame: CGRect, onScreen: Bool,
        frontPID: Int32, focused: CGRect?, hitID: UInt32?
    ) -> Bool {
        id == self.id && pid == self.pid && frame == self.frame && onScreen && frontPID == self.pid
            && focused == self.frame && hitID == self.id
    }
}
