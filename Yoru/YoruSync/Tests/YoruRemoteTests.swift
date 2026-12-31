import XCTest
import Foundation
@testable import YoruSync

private let root = "MFkwEwYHKoZIzj0CAQYIKoZIzj0DAQcDQgAEd1lAbfRR7N/+PnudQkMvAtXmiQ041e811bCBXUtS2vFR1+lHJxb3BrrzQQJTwkWg1ajrPzz/gMwgwbUR8+/bdA=="
private let otherRoot = "MFkwEwYHKoZIzj0CAQYIKoZIzj0DAQcDQgAEk/Roz6Ka9YRfHUOMA7BGrcGAkku+3eXGns9iuw09p3WyWGo+USLLd7C0Rwd8+eTR9EOt33T7Oin7ygEi98pBiQ=="
private let texts = ["1/1:synmlpbzfztP3faF+hLkNZkEAhxfZj8IDH8x/QBkpQFSQ8x3Ggee1EQIWNORb4p+iaDWwF2o63+1IxMukerpemn7UTqwA10GdadvPzKC0dGiBnfCuHBs26FJedaGktWzCOPv9c9NPdDLq7X2Sc7aweTdN8I2tWzxKiWWpNkkRnXd5e1saYpZrNuj1UrTiD5TKRcIdjNU0xLrLtLJej1nj/vd9mtaO+jQos6k6S/7b8wtC5Qd9kZZvhGKXqy5JYIbuXwJlnNJVGlT5Nzc2UOazm9B6ks4fBcZDrjMjT4qSoqCuTdXvXd4icezrTdv5WWs7Ss3YtLj123bJ/+OK70kpUMwmS1qz6CdTgs4AjI8KqO7KdpxoLJA811PbeBSDzQHGrJiQAnz+0s8jKrOi4cHqZkH8X/WtI5Xgg4sQy61SCEuPqHzom7FRG3RhbHDpRxYUGghBhTsK4A5JCuu//JZB+rKNGtUgASeQjSYI0UXVt5LifjocOsLt5TlonxBKPresfg57xrH+qfAT1eE2QYnmc5KHCDnGp40XwsAdAeSOGMmXWOJtwIRcP8nonVARS921WfcGA6MlUJEumM22YzPsH0P6gNT9Jgt5mER+gqvfTiL8VMEZrUnOVSsD1Ojay4upj+TThOt5fjGE/TpCFEasamYYe5SckPm2xIL8WWCAau89N+T"]
private let parts = ["1/4:thZ6oq0DcUAXC9vEeKGXgY8lEvumSxb6wpuEHNSohXeNWoepHL6I2ZOFsL7UO9xOQ7y6UMRMwD6jy8cacD+iFmqY4/FhlEdQjKcw3AFDS28LllQV3vzMyiHJ4xPq4OX2Cpf6U90i59kEFW2EeV+9oxkK+85XbFPDDB8UxzyUZ4MiFsxa3LRipKI7blsNhIIU4CQNq7+m", "2/4:29z8rmnuKa+F/M5wdpQrSvIaHclUlesi89r6haA45Mi4LcBLgoJ7K9zGdX3OsFg2Fu7phDpTmno3zwOhGqynMdiwjDlZWQ5x+9y8aPnpe6gTOuUcI9RSv5uqawMejvx6J9Olrxt9hmXE8R6Xb61zKq5u8JxRgfDGhjFxmUWBDbiIBLLCh5Ge0L/Muq98POPLcNhQEJA5", "3/4:6RrdlW7n3f5g811Y1mEXEAH0vFEtN572RJ+4hCp59wLgpBB1C03B4x1a7wiJKKAtjSrBP4SedWEi+nYvanOUNrb1CHmAGuxkV1vBCe56oXx/Hm53yg6Ux37CeIOgik0THXASUDGNE/dFrB0F+YDgUk3dH6r0cwtCskAL8f1+V1HhdQTFckn8mJkq2M2CFxS6m/hPT8QV", "4/4:xAa0a9vGvI64aURpuCxymuj0s/HtHiOn0ph49xDoXzyx1yjErC1upYdlfyhNKRL3rnW4BNheWsx7pPYfL+sIXW5pZTg="]
private let forged = ["1/4:mUieB8xOHZNq7WFjUqSAskVshodRK1j1Q5QQr0g9On7Siipcpgb/52yL1SSEEPEz0HAWymE2Alq5zDZLSYUfp8xlvFaFNmXRlqhB9MGDHFW9thY1CDgMOUIYIG2yRb/1dteRCP3HF1CMECv8XwZMRmTefVjcDA/rCb3s33iw6T7hXOzKZN4IGhzl3QvzevDCSFCFEMdf", "2/4:WiYUe++r1pDDDscN9P9poNU5yuHHrrfSv91a5ArgcShdUxW7+TG8zu/eho+5UDaKkC2fYeYUJN+JAaP0Ya3mOztzVZUJg6lPo8aqI9yccRlkmRymXWCyzu2j4dTF3Xm3eV96aC3bqzAS47zDWmDAQHkWTOKUl9G+u2lqRQ+z/qC5pl+ePXyh5CVVFCPJIv7wtwuHqR31", "3/4:59vkcnMe4M/sIha2Rm452pg9QKiKcWWOuOqcfwgBnRYHrcH3dPu69sbWrqstNb2EIJmeU+SaaepLfe+IslEn92HytqTBb2BksCnsd2wJbkbP0iJQjszxZfwAy2HsfcjyR1diSDSssQwwNV1R1Q+92WQdhSOemNiU/9fYuyjSzIZYTeO8qVBpd8n+pC625l2SKE76j6yp", "4/4:Gjs+x5XJy09MiD9+2jUDjebGERRuyZdV4oRKZ4vAMYIjiOcWgYc/2mcC2Jd5iJ9y+CpepCi/SAgFkdmxWwgWjdUHGg=="]
private let releaseTexts = ["1/1:6ioGUaEqVP4mjGCvpTDEgwfvB/R1g7/60h/C6b0giafwb8GhutgOaXZ7ItSGQLgPBqhnRhKgyEQB6P1bqpYQ2x2bdFX5FqRLE7jN9fx832KPoQJzAXB741U2xbwiRl/FFo6GVBo/9F+BSiOo83lfh71XM+GeYngODouBalvzEbzr5s6XNoRN197HWwpTNgE30Nq5xovdkWSJAOjQFy2DRqaTP0v4fvRe5Ztti1JzG9NqzdVKTfZma+zMN1PXfkqzESTMp+ySAlKFjqGhNKTaQUTrpU+Ha7zSNO7ovftHi0jlUdNivniZvMfZZUffsaAqFb6EuFJ5v4phZ+bZuZfI3JRGen384Tjm38WE7/Tu+lCE1hMxedo77Y/Zctbeb2QtAG3I7dNYF60FMVNCQ1Il6J6svUBZtWdjAfF0CI6BkWYD/9uM9Kc2eDu1eIm/jDW9+f95iMWOwULyalKkNDXtzX0QMphGA/hzKvGpOAjvRRil+f6bCsScQXscgUcr8Q251kvh7zCcdE5GSHymIV+Ym5Xmhrr9tltJEGTq4ArkoohbtLzTuL1MD8qe4iv9B7WNd3fM3ODtCZcxDc5kCrvMRZnOLCOsx3U+Lmy74SiYEs1KN1jH60a+e9uiVx8zgznJbj/pOaKXhRMAd7w0pChRlURZjqJWaI0QsQdoHl3NFj6Y+JkVqdSrXhjhVw=="]

final class YoruRemoteTests: XCTestCase {
    private func body(_ answer: YoruRemoteAnswer?) -> [String: Any]? {
        return answer.flatMap { (try? JSONSerialization.jsonObject(with: $0.body)) as? [String: Any] }
    }

    func testOpen() {
        let answer = yoruOpenRemote(texts, root: root, now: 1000, minCertificate: 0)
        XCTAssertEqual(answer?.certificate, 3)
        XCTAssertEqual(self.body(answer)?["support"] as? String, "OneBot")
        XCTAssertEqual(yoruOpenRemote(parts.reversed(), root: root, now: 1000, minCertificate: 3), answer)
        XCTAssertGreaterThan(parts.count, 1)
    }

    func testReleaseKey() {
        XCTAssertEqual(self.body(yoruOpenRemote(releaseTexts, now: 1600000000, minCertificate: 0))?["t"] as? Int, 100)
        XCTAssertNil(yoruOpenRemote(releaseTexts, now: 1800000000, minCertificate: 0))
        XCTAssertNil(yoruOpenRemote(texts, now: 1000, minCertificate: 0))
    }

    func testRefused() {
        XCTAssertNil(yoruOpenRemote(texts, root: otherRoot, now: 1000, minCertificate: 0))
        XCTAssertNil(yoruOpenRemote(texts, root: root, now: 2000, minCertificate: 0))
        XCTAssertNil(yoruOpenRemote(texts, root: root, now: 1000, minCertificate: 4))
        XCTAssertNil(yoruOpenRemote(forged, root: root, now: 1000, minCertificate: 0))
        XCTAssertNil(yoruOpenRemote(Array(parts.dropLast()), root: root, now: 1000, minCertificate: 0))
        for broken in [[], [""], ["1/1:"], ["1/1:AAAA"], ["0/0:"], ["2/1:AAAA"], ["1/99999999:AAAA"], ["text"]] {
            XCTAssertNil(yoruOpenRemote(broken, root: root, now: 1000, minCertificate: 0))
        }
    }
}
