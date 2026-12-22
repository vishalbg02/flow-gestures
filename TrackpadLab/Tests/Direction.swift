import Foundation
@main enum Direction {
    static func main() {
        for direction in [-1.0,1.0] {
            var passed=0
            for rate in [60,90,120] {
                for x in [0.885,0.92,0.95,0.99] {
                    for height in [0.3,0.5,0.7] {
                        var edge=Edge()
                        edge.width=0.12;edge.requireHold=true
                        for i in 0...rate/2 {
                            let t=Double(i)/Double(rate)
                            let y=height+direction*0.6*max(0,t-0.20)
                            edge.receive(Sample("F \(i+1) \(t) 1 1 \(i==0 ? 3:4) \(x) \(y)")!)
                        }
                        precondition(edge.slides==1 && (direction>0 ? edge.up:edge.down)==1)
                        passed+=1
                    }
                }
            }
            print("Synthetic",direction>0 ? "up":"down",passed,"of 36 passed")
        }
    }
}
