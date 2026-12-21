#if DEBUG
import Foundation
import CryptoKit

enum PhotoChecks {
    // Public synthetic one-color fixtures from the Aurora test suite.
    static func test()throws{
        let key=try MobileExchange.key("AAECAwQFBgcICQoLDA0ODxAREhMUFRYXGBkaGxwdHh8")
        let uid="11111111-1111-1111-1111-111111111111"
        let line=try PhotoChannel(owner:uid,workspace:String(repeating:"1",count:32),key:key)
        let other=try PhotoChannel(owner:uid,workspace:String(repeating:"2",count:32),key:key)
        let body="AAECAwQFBgcICQoLhLKy66ObQdP4WS1GjdvqMiQFGG+1XSJYugSkyo+pTY48DXXMXKGHX4Wt01Y1F3N8ZhJC6q3RhZZT4BB78p+ILHIV8ks45Sl+vqU2Td1OaDLeta12cifPuHP6zFh1ZKoI+ENeSN2iVtHvfJzA"
        guard let bytes=Data(base64Encoded:body),let jpeg=Data(base64Encoded:"/9j/4AAQSkZJRgABAQEAZABkAAD/2wBDAAYEBQYFBAYGBQYHBwYIChAKCgkJChQODwwQFxQYGBcUFhYaHSUfGhsjHBYWICwgIyYnKSopGR8tMC0oMCUoKSj/2wBDAQcHBwoIChMKChMoGhYaKCgoKCgoKCgoKCgoKCgoKCgoKCgoKCgoKCgoKCgoKCgoKCgoKCgoKCgoKCgoKCgoKCj/wAARCAAiACQDASIAAhEBAxEB/8QAHwAAAQUBAQEBAQEAAAAAAAAAAAECAwQFBgcICQoL/8QAtRAAAgEDAwIEAwUFBAQAAAF9AQIDAAQRBRIhMUEGE1FhByJxFDKBkaEII0KxwRVS0fAkM2JyggkKFhcYGRolJicoKSo0NTY3ODk6Q0RFRkdISUpTVFVWV1hZWmNkZWZnaGlqc3R1dnd4eXqDhIWGh4iJipKTlJWWl5iZmqKjpKWmp6ipqrKztLW2t7i5usLDxMXGx8jJytLT1NXW19jZ2uHi4+Tl5ufo6erx8vP09fb3+Pn6/8QAHwEAAwEBAQEBAQEBAQAAAAAAAAECAwQFBgcICQoL/8QAtREAAgECBAQDBAcFBAQAAQJ3AAECAxEEBSExBhJBUQdhcRMiMoEIFEKRobHBCSMzUvAVYnLRChYkNOEl8RcYGRomJygpKjU2Nzg5OkNERUZHSElKU1RVVldYWVpjZGVmZ2hpanN0dXZ3eHl6goOEhYaHiImKkpOUlZaXmJmaoqOkpaanqKmqsrO0tba3uLm6wsPExcbHyMnK0tPU1dbX2Nna4uPk5ebn6Onq8vP09fb3+Pn6/9oADAMBAAIRAxEAPwCzRRRXrn5cFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQB//9k="),
              let webp=Data(base64Encoded:"UklGRkoAAABXRUJQVlA4ID4AAABQAwCdASokACIAPj0ejUUiIaERxAAgA8SzgDsAABzUeqUEAAD+tlf/2psVU87v//3nz/7nz/7nz/nGAAAAAA==") else{throw PhotoIssue.image}
        let head=PhotoHead(id:"87c3a14b693dbc698b9b99dcb978a432",sender:"aurora",bytes:bytes.count)
        let packet=try line.decode(head,body)
        let sealed=try line.seal(day:"2026-11-03",photo:jpeg,nonce:AES.GCM.Nonce(data:Data(0..<12)))
        var tampered=bytes
        tampered[14] ^= 1
        guard line.channel=="915a142b91408e412d3941602e766695",packet.day=="2026-11-03",
              packet.photo==webp,sealed.id=="88b916acc628c09a0d28b47ed1083752",sealed.body=="AAECAwQFBgcICQoLhLKy66ObQdP4WYDXNH2gIm5DBmz3DHUJgkCaro+p4lY803TgfKSjWr+Wy952MlXbf9xSwKQcPxx87h9rNvI5MGoCGOt5AO7AtOzjgT6lmd0MckGussEcV2rl4WjRQW5qwtTxhaVnYGJV9RVboGwCY2ilrWoL5yR4I2rtaFtGOPqvLRy+mpPW8Nv3myRUhU717fbdhUw4qUhnx1z2/zRBKkNi9lkIMYK6M0gcZkU+XTTZ6suYqrJJ/Hap5Hks/soAVhbP5xqjnUJfbWzQHQT/NsgzEvsh2wvm7ny95Wdl28BCdPBef9KHk+V7LIs8QejHC7oeBLWmrXehM1lamz38WCKt5X/tn+K7eRnXA52j05Furyt7ATnbce5OlteLWRp3IHouIfufF+zD9sgBUy2cK37dLdB8wvOiq6dbNpkKNS+7dTM9BynC6Gs8Y7EhDOKtKqVamxgXkjtRdYz48YIHm+2x0f3rSW7v37ynbtmf5N7C/Sq14PT4yXFsg/ok+RO5iZmSkfmyJrjgHURhzih6MGSvdHJWQS0lheK8vd/z4vKg9rnmwYv4wJMbuB7dM0krxiDzx7fyz5rMZH463cvQHl++RDYXYLGppq/94jYiFu5Nu32E+GKSrz6s8IuJP72Z1OqY2sUd8jj7R80XIISVDFQFW5Nv0IYp56Oxyt+hTLACv/BSjrk9WRPOH+sJJn4F7dOQiu3CGjlbNcdAB6GKmL0XJv2LwhdzFgjR6cC0WLxO1csdFCR4dOjEDwqe5CfwYXRTY/mW8qvfsSMM/q5ceVsNUedZQ+Tvc1noxZhspUrSPIQb6HxtkjK3wHFkuf8DFR2stxU2dMloo+HMylmvpRB2/bT5PEuLTwZ0KDKAILrTsizzG0+B3TZfoWD12tD2AavpeZ3fSFGPB+OIP0b9tFSSwg==",
              (try? other.decode(head,body))==nil,
              (try? line.decode(head,tampered.base64EncodedString()))==nil,
              (try? line.decode(PhotoHead(id:head.id,sender:"vesper",bytes:head.bytes),body))==nil,
              (try? line.seal(day:"2026-02-30",photo:jpeg))==nil else{throw PhotoIssue.image}
        var files:[UUID:Data]=[:],refs=[UUID]()
        let vault=PrintVault(read:{id in guard let value=files[id] else{throw PhotoIssue.save};return value},
                             write:{data in let id=UUID();files[id]=data;return id},discard:{id in files[id]=nil})
        guard (try? vault.store(packet,ids:[],commit:{_ in false}))==nil,files.isEmpty,
              try vault.store(packet,ids:[],commit:{list in refs=list;return true}),
              try !vault.store(packet,ids:refs,commit:{$0==refs}),
              refs.count==1,files.count==1,
              (try? vault.store(packet,ids:(1...6).map{_ in UUID()},commit:{_ in true}))==nil,files.count==1 else{throw PhotoIssue.save}
    }
}
#endif
