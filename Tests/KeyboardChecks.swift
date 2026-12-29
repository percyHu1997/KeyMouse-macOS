import Foundation
extension Check {
    static func checkKeyboard() throws {
        var info=[UInt8](repeating:0,count:38)
        info[0]=170;info[1]=85;info[28]=8;info[29]=1
        var matrix=[UInt8](repeating:0,count:336)
        for n in VKey.positions {
            matrix.replaceSubrange(3*n..<(3*n+3),with:[32,0,4])
        }
        for (n,key) in [(0,VKey(32,0,41)),(65,VKey(32,0,25)),(85,VKey(160,1,0)),(89,VKey(32,0,79))] {
            matrix.replaceSubrange(3*n..<(3*n+3),with:key.bytes)
        }
        let base=VProfile(device:VProfile.product,info:info,factory:matrix,
                          settings:[UInt8](repeating:0,count:56),layout:matrix)
        try base.validate()
        check(Set(VKey.positions).count == VKey.positions.count)
        check(base.version == "0108")
        check(base.key(65).label=="V" && base.key(85).label=="Fn")
        check(VKey(32,8,6).label=="⌘C")
        check(VBattery([94,0])?.text == "94%")
        check(VBattery([40,2])?.charging == true)
        check(VBattery([255,2]) == nil && VBattery([]) == nil)
        // A mapping already on the keyboard is not a new edit.
        var saved = base
        saved.assign(29,VKey(32,0,76))
        var edit = saved
        check(edit.pendingKeys(since:saved).isEmpty && edit.pendingKeys(since:nil).isEmpty)
        edit.setSleep(180)
        check(edit.pendingKeys(since:saved).isEmpty)
        edit.assign(29,edit.key(29,original:true))
        check(edit.pendingKeys(since:saved) == [29])
        edit.assign(11,VKey(32,0,69))
        check(edit.pendingKeys(since:saved) == [11,29])
        check(edit.pendingKeys(since:edit).isEmpty)
        edit.replace(.layout,from:saved)
        check(edit.pendingKeys(since:saved).isEmpty)
        for i in VKey.editable {
            for key in [VKey(32,8,6),VKey(32,0,76),VKey(48,233,0),VKey(32,4,0)] {
                var d=base;d.assign(i,key)
                try d.validateEdit(from:base,page:.layout)
                check(d.key(i) == key)
                d.assign(i,d.key(i,original:true))
                check(d==base)
            }
        }
        for i in [13,57,61,74,78,85,86,90,111] {
            var d=base;d.assign(i,VKey(32,8,6));check(d == base)
            d.layout[i*3+1]=7
            check((try? d.validateEdit(from:base,page:.layout)) == nil)
        }
        var p=base
        for value in VProfile.sleeps {
            p.setSleep(value);check(p.sleep==value);try p.validateEdit(from:base,page:.settings)
        }
        for mode in 0...18 {
            p.setEffect(mode);check(p.effect==mode);try p.validateEdit(from:base,page:.settings)
        }
        p.assign(1,VKey(32,8,6))
        check((try? p.validateEdit(from:base,page:.layout)) == nil)
        check((try? p.validateEdit(from:base,page:.settings)) == nil)
        p.replace(.layout,from:base);p.settings[26]=42
        check((try? p.validateEdit(from:base,page:.settings)) == nil)
        p.settings.removeLast()
        check((try? p.validate()) == nil)
        for cmd in [VCommand.info,.config,.main,.defaults,.writeMain,.writeConfig] {
            var count=0
            let data=[UInt8](repeating:99,count:cmd.size)
            for offset in stride(from:0,to:cmd.size,by:24) {
                let block=Array(data[offset..<min(offset+24,cmd.size)])
                let request=try cmd.packet(seq:0x1234,offset:offset,bytes:cmd.writing ? block : [])
                check(request.count == 64 && request.prefix(4).elementsEqual([4,52,18,cmd.rawValue]))
                check(Int(request[5]) + 256*Int(request[6]) == offset)
                check(request[4] == UInt8(block.count))
                if cmd.writing {check(request[8..<(8+block.count)].elementsEqual(block))}
                else {check(request[8...].allSatisfy{$0 == 0})}
                count+=Int(request[4])
                check(VCommand.valid(request,for:request))
                for index in 0..<8 {
                    var bad=request; bad[index] ^= 1
                    check(!VCommand.valid(bad,for:request))
                }
            }
            check(count == cmd.size)
            check((try? cmd.packet(seq:0,offset:0))==nil)
            check((try? cmd.packet(seq:1,offset:cmd.size))==nil)
        }
        check((try? VCommand.writeConfig.packet(seq:1,bytes:[3]))==nil)
        check((try? VCommand.config.packet(seq:1,bytes:[3]))==nil)
        check(!VCommand.valid([],for:[]))
    }
}
