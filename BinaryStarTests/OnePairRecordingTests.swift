//
//  OnePairRecordingTests.swift
//  BinaryStarTests
//

import Foundation
import Testing
@testable import BinaryStar

/// One pair of tones must sound exactly as it did before there could be more.
struct OnePairRecordingTests {
    enum Scenario: CaseIterable, Sendable {
        case pinkNoiseAndFrequencyChanges, oceanSurf, sleep, wake

        func render(sampleRate: Double) -> Recorder {
            func targets(
                _ left: Double, _ right: Double, _ type: NoiseType, _ level: Double, _ ending: SessionEnding = .sleep
            ) -> ToneTargets {
                ToneTargets(
                    tones: TonePair(left: left, right: right), noiseLevel: level, noiseType: type, ending: ending,
                    isPlaying: true
                )
            }
            var recorder = Recorder(sampleRate: sampleRate, waveSeed: 7)
            switch self {
            case .pinkNoiseAndFrequencyChanges:
                recorder.record(targets(200, 206, .pink, 0.2), seconds: 2)
                recorder.record(targets(310.5, 299.5, .pink, 0.2), seconds: 1)
                recorder.record(targets(100, 104, .pink, 0.6), seconds: 1)
            case .oceanSurf:
                recorder.record(targets(200, 206, .oceanSurf, 0.5), seconds: 12)
            case .sleep:
                recorder.generator.timeRemaining = 125
                recorder.record(targets(200, 206, .pink, 0.2, .sleep), seconds: 126)
            case .wake:
                recorder.generator.timeRemaining = 185
                recorder.record(targets(200, 206, .pink, 0.2, .wake), seconds: 186)
            }
            return recorder
        }
    }

    /// Any difference in a frequency or in the noise carries on into every later
    /// sample, so a few hundred of them are enough to notice it.
    @Test(arguments: [44_100.0, 48_000.0], Scenario.allCases)
    func onePairMatchesTheRecordingFromBeforeLayers(sampleRate: Double, scenario: Scenario) throws {
        let data = try #require(Self.recordings[Int(sampleRate)]?[scenario].flatMap { Data(base64Encoded: $0) })
        let expected = data.withUnsafeBytes { bytes in
            stride(from: 0, to: bytes.count, by: 4).map {
                Float(bitPattern: UInt32(littleEndian: bytes.loadUnaligned(fromByteOffset: $0, as: UInt32.self)))
            }
        }
        #expect(expected.count == 250)

        let recorder = scenario.render(sampleRate: sampleRate)
        let step = recorder.left.count / 125
        let samples = [recorder.left, recorder.right].flatMap { ear in (0..<125).map { ear[$0 * step + step / 2] } }
        #expect(peak(expected) > 0.1)
        // `sin` can round differently from one version of iOS to the next.
        #expect(peak(difference(samples, expected)) < 0.000_001)
    }

    /// Made by the generator in commit 4ab6cf2, the last one with a single pair:
    /// 125 evenly spaced samples from the left ear, and then the same from the
    /// right, as 32-bit floats.
    private static let recordings: [Int: [Scenario: String]] = [
        44_100: [
            .pinkNoiseAndFrequencyChanges: """
                zlibOOyOArrCcMC5e0EWO3nc5bt2lOY7aXigu3M56bp9mDg8sVXvvEKH7Dz8kbW8kPiNO+Ek4zxaW3C9cX9KPXNbF70dFIi8ZHR7PWEwmL0Z/qk9\
                fFFIvVwG8bz6INk9IgIBvq3/Az5TLla91eWbvFKywD3jrCq+xwMYPjby0b2PUJS8su4fPv8ab76jXlA+NkSJvclig709WUk+BodvvuISSD6QZLy9\
                xctVvXxtPD5pvWy+WUx2PnnlgL2KifK9fvVFPiypgr4CXGQ+hkS0vdqA0r0RCzU+appPvoehYj5XoZS9Umu7vQkhOD6W0Wi+A6ZbPozi97wPDNC9\
                cLbUPSgwjjxplnS9XUEUvgPlcr7/R3++fxmLvvlZLr6r06e9L0QmPVj8zz0PQ2M+i4uCPgwagj71oXk+AK0mPkROdDwGT6m9dlMEvnT+Vb7OQ2G+\
                w/6IvjbMS76Wtf+9C8FwvKwXST3agzs+vR1dPmilXD4AY2M+ucxmPicGeL5PTQ+9mH1gvn5hRTx2pyI+EoygPoJyqj2W9l++iiRKvvthDT6rJGY+\
                wCazveLusb6XH1i+5x+zPq1lCT7XCwS9LHWsvj1PiD15GTw+MGocPbT3HL679nq+dKk+vmIDxj3Virc+iK3DvR7xL74pgou7oCQ0PnggTD4u5cQ4\
                FkYOupMZ9zjT2ec6JGfSu0pdEzwogx282AEaPHkqjzrXz4K8ly8IPQ3NFr2DYAU9VGzQu7dsk7yrLn89aNOMvfVFlz2Czdq8kZu1vGBGcj3zK6u9\
                7JXVPSX9vL2F7447zANdPYVhxr0sSwA+yvcVvlNiTT0oAV49PRUGvk9rQz5FJTu+2V8EPqutxrzXcb+9hp9FPs2Wbb5WrFY+tOOFvd2w97wEyks+\
                ZWZ3vo9baz7nQlG+/ykIPV81vD0v8xu+6SN4Pr9jXb7Vs9k9j2jfPHfTUL4jV1w+OgeIvlLiMj5SAZa8M/gfviGQSj58m5C+TqVKPvinxb2CXuk8\
                whpavlaqZz5YXs69oksqPRz39D0rDW++A/GKPgV9Qb5Nzhc+k1abvME6272nhPo9g6h9vhKaVj7HlSi+3ilMPOUDmj0cRy2+WTuEPpmjdb70OSA+\
                c+qrvahvDr487DY+aW57vstdSj7sYjC+KLSwPZ8krj3hYSu+REh1PpTgTb7ChRw+T9aNu8lfjL70xPk9Ku42Pp/ygr5rZ7g9V8izPZCoX76X/G4+\
                3H6NPhWprr7OWjY+fc6NPR8KYL4tjNs9hHeNPsFbjL7y/4E9lhByPoGNgr5m1o09SF22PeU5fL6Wg5w9ED9gPrJgTr7OM4C9XgcvPg==
                """,
            .oceanSurf: """
                q+Hrub4h1rt4LNq5WZsBPW+2GT37UwS9zbqsvdWVNLyFdxE+hYEGPmwVnL3BIQu+gkROvQjUOj7fsMQ9/O8Dvf2oir5/rAa+9bZoPtFWaj6XB429\
                gDGRvssjJr4UTxI+0HBRPrko5b2juIm+evb7vfr9CD5i7G0+HO4fvclPjL5Bvgu+EaIYPp55dz5R0A68MSuCvj4gyb2pkKs9L7V7PtxrXDvkeVW+\
                BA06vsmVEj7Nf34+Iy0EPQaLc77q4Tm+6LzVPdkRdj5a+G49OMyAvh5yXL4iX5s97dOBPqYNoj1rrFq+bTg7vqu7bT0WvoA+cO/WPVupOr64hz2+\
                B0k4PVmogj6uMNo9At4Vvp7pc75GZdc8bi51PnvIFD6GAQ6+Tm5yvpXi4rtkU4I+OGMXPny2Dr4QqHq+TazWvM2Ybz5a+Vo+lR7RvSJig757hVK9\
                yQtPPlyBRT4dhbW9EcNtvg+VIb30sGY+dXpGPgq2rL22bXu+WYvXvd+5LD5bxVs+Y6OKvbewZL7nBhy+c+MOPoFYPD5lfc85ujJJvpYRaL5LhUI+\
                1Cx4PldeHjw0bHO+P5eWvhugeD49ymU+2kSHvQSElb7t7hi+FwUKPneZfT7GiEo9u+k/vsUTBL2SvCM+2wCBPgQycj2j2yq+IAWNvi79ij1WEvK5\
                PLCLu47nDjzN99k88zHOu4CHk73bhii89e4BPlVGJj10SQm+zWHvvZEcwD0YPYw+c2P3vXReRL5UqTU9Pt1+PmGULD5k0cm+UGLhvKVDtT4/k1U+\
                XyUnvaTpV77QFZs9swSRPrAGyjyX51G+Pq3DPAE0fT7ItBI+7oRfvekTN754nT4+pPw5PuxVUb0S+ZO+q6MJPMLRoT611H49qopjvn27/r2E3y4+\
                rgdNPiHGA75j83q+OoKTPfIfhT5nn/W7uidcvq18kb32IE8+PbPvPavXQb6TDiq+qbYFPpV1UD7bIY29+HpbvqY0wjt5sWw+q+yKPfgDYr7AEyG+\
                owUkPnsLQz6c2wC+l214vjYFdz0oQIU+1gS6PCjAhL6qeri9JGdOPhhLET6RLTm+3o5fvqFo9z1YpnE+5K9OvS2bcL7MyHe8RohxPo+IkD2K13C+\
                VDgWvs5pIj4tj1k+rt/2vYrbXr7ezO08vh+HPkvtKz3+BGS+yoLLvTGUUj5U/ik++VQ6vpafdb4UbM49sTB0PpP38bxYQ4S+h8dIvcckdT5qTug9\
                ZTF3vtXFWr5Ms1w+h5xVPkVFib18f46+AXvSPaZQpz6IQTc9KQhVvhbthb2KFbQ9M1JvPjboAr36DD2+3uWIPif6lD5/dIQ9Xytxvg==
                """,
            .sleep: """
                58qevUUIIj5FQdW8fQXxvaO6Rz7KX4++VkE8PpP7tL2Zs7C9O5NLPu9cfr6cITw+mTFRvYPnbL0Rvj8+t8t7vv7DPD75yyS9QP1rvR97Ij647iy+\
                sLspPi0Klr3CASu8e9N4PQF7J74XRDQ+Ef/Jvb9L0ztgbas9LuQdvm8hID7KMLi9tlzvPDnahT2RLdC9m+X5PaIivr0iJxk9iZlpPctNtb3b1+w9\
                an/HvRGlWj17vSY9EHGhvc808D2xt7W9B6woPdP/UTyfLmG9NletPZC8sb1CnCI9GPs6vCn4P70ZwaA95LyovUIWLz3H69e77wsovSUcgT0KfXq9\
                lFJDPXFMIrwwncC8xgtOPUFxUr0QTg499Ua2vKQAfbwwjBU9fzMovesbKD2AsWe8zHrNuy3dzTxxhB299bkGPVw9k7x4rQC7rKpYPM+1BL1uass8\
                XT6NvIuyzLra7FY8Kc2OvHJyqjwIAoe88EHDO0/a6TsisYy8oVuLPPYKG7xhpTM7e2iQOvKGFbxCSjA8NswRvKzBmDv/H4U6VADSu/8yAzzq0pi7\
                I1k1Ox/sgzrbjWm7gWWnO2z0Xrua7bw6nQapONwNzLoMtQM7TontusN3kzozpRW5pevVuZIiCjreitW5j3UaOX+J5LeDdy231pJ1NgAAAABm01q9\
                vmFwPE3iCT6fUVa+0lJEPsJtnz0Zw3a+xYVxPr/mM72yGB++E/l0PgXM1b0rjd+9TyVRPoTpQL7hnMO7kakdPgKqUr7TvqM9bN+rPTAVOr7sgCY+\
                d0+8u54DKr5gmj8+nHWEvT+Mjr1w41Q+FHnkvSV/JTxUm/w9DosNvi1S0Tz+xJs99koivvXstD3rB1c9qt0OvsVRzD1mYDS9ZwlevVVLBT7UbW29\
                xIbPvBLXvj3hW/G9YnVCPdzIYj0ukMy9RHidPfyQhDwKuZG96UaePaNNVLwX7yu9RxydPVSqLL3QlgC9cQ2EPUQphb0K7dA7OLE8PQi7kL0vNAk9\
                +XKTPLXwY72ZWzk9S4lfOiG6PL0tzlc9GKS+vCqSp7xhA1A9d3scvZgd3zphuP88WyL1vBbmtjwAnhU8Z0gCvXSQxzy/dOw7YOjYvGXb6Dw7ulW8\
                isZLvK8f/jxRt1+8KzJxu9Zaozww5YS8o6G4O4WnGTytzJa8dhk7PEYqUTuWqUu8dTRFPDBhH7s3W527o1gnPNIb2bu0eSO7QQcEPK/R3bt2wHY6\
                XUEaOyAfmLuJ9x47QuBiOmTITbsuG8k68/CluZIiaLpkXdM6u1Amujg9CboVCUw6e1PkubKEaLeAkSU5GNzFuHdnpjci1Mc1AAAAAA==
                """,
            .wake: """
                GurCvayFEz4nWBM9kXUCvoCJRj5JJYu+qqhJPh9wP73Olf69bMdCPiBbir78ZmE+BMZDvUMTYr223WI+Aw1yvoJ9eT7/nLu961g9vaAtNz7qc2i+\
                aZWCPjv9xb2UpWK97ugfPryleb5yKV8+edYhvsHshz2aHsw9If5kvhOyhj4+Lg2+uocpPVTYrj0yZVm+jCd5Psp/T756xnE9IHrfPYulVr60eZk+\
                pM1VvtlR3z2Z6VA9oLMgvjImbj4NNne+2Y+rPWnsozpYB02+/3aGPso3cL7AKMo9Gzk/PPHAD75Nw10+a605vmw6GT52LEi8m4TuvbckXD462Iy+\
                uFQyPvijYr1GzQW+1UFyPuJcYr7JZm0+SsbCvS40j73dXHA+nomYvixXZz4hZZW9rDxSvRhxHj4BfIa+ZuNKPsnGCL7lxUG9StIhPh9UaL6tIng+\
                O7QMvstN4jxdd/49FB14vsE4fz6pUVW+NY2uO3LMIj4McVW+nkxsPl4EV75XC84920zNPU+pV74AEVU+ptBpvsm99T25Lgo9bwUivrCniD7okXS+\
                NIwRPnBfFD3o4Q++ZkpvPvVMYr5Rpjc+7TXPvEriFL6RH3k+fgaAvlBaOT6ACN089Cq2vWA1JT6MGOm9DTuPPW+/KrwK5ru7pXdeOwAAAACQmdA9\
                EURqvmN1WT6vbXO+CVlLPpteF76EiwU++d/IvO3kIr4RQXE+VGUdvp88E751GgQ+1HySPrjdBD757Jg94aUEPoVmez6iW/E9dwlZvj0Raz2Lwmy9\
                O2MePpruhr5M9zC+cX9kvY3F/L1maXi+003HPaQqlLsnpBA+SaB7vkZmar7To1i+RO1zvkk0VD6BODO+Ac2DPnzPUD1jMIs72ktBPnqAjT1gNOq9\
                QDhCvkUs4z1iQfY9ESpMvs5twTwbmZq9Q7NnPriqgT4LzBw+ba97vhdigz5m5xi+kgV6vo77HL6P+W4+7Olavl8hfT6ARmU+hXSHPpR2971r3K29\
                AC1NvjnLAT0FvfC85bF3vq7AUT5wlo++lBsFvn7FEL6ui1u+VEkiPuZfjL6hmdQ9pEhQPktBTT1OHYu+FJ50Pm7yN74JVz2+qIQMvthmcr51jZa8\
                mlF9PWlVxj2ykiC+C+yBvjZtOL7Av+c96VzqPVj5Rr1FMZm9omcjPp38hz5ACnc+IJBKPhhBO77ZHbC9wOcPPrJFD77bEzK+53VpPud8bT76PeU9\
                4n+APXJ8ED6Gx1Q+HixMPhult73qF3C+sxs3Pjitxj0xGmC+XMJ7PqnNtr1NJoy74wL/PScS+r0MhZQ9cdibvAvkRDtCQgU7AAAAAA==
                """,
        ],
        48_000: [
            .pinkNoiseAndFrequencyChanges: """
                NtmDOJTLBbp24vO4/ycFO1fss7uMNvA7G7Tau1iUybrr7kg8ADfyvAI91zw362a8czKXu1wk3Txpk4i9A8CRPb1jN73dKKa7fc1TPaXuqb1M4do9\
                1TxXvaQwvTszgYo97EDuvRQlCz7AGMC99FngO9sWuD2FdDa+xQcqPi7k1r3WjRM8AnAGPpZPdb53xWE+i03qvauXlLy7agw+tw10vn72ST7PeR2+\
                2X/AOPS1CT51S2m+lliQPtOpFr6LlQY60vXvPWcghb732Gw+1Jw3vkKXCL2wBDU+3b5rvqw9fT42JiK+KNcFPUDRGz40Yo2+uVGHPirgJL69MA88\
                p6pQvVHePT75dKg9J32DvX7Yx72Ibia+VoVJvqJedb7Jtkq+A1InviSqmr0/HKM9GRwJPpjYTj7/BWQ+drJ0PrSwLj5dtjk+RQEWPIVmub069Rq+\
                ctWFvjfuZr46AmS+A19zviHyz72NNPC8JnvPPRw7Nj4OxIs+8g6KPns8Nr0ehdq9VFTEvsbu0D0j/4Q9VkxYPoT9Ur0f+X++/13BPUj2jj61lSc+\
                w1bxvUmcTb6rQ1I9sn0TPv5ygD6rrX2+BP95vprmdD75dos+Ik2RPvC9X75n1Gi+Op2uPFTKuT4hpoY+XzUOvujYO75l0e+7im61PqrIBT6udcc4\
                RHvHudm+wTn8bp067vyvuxyiCzys00i8eMHWO7ENUzui2YG84zgVPYz82byDRqQ8DyRbOzsFyrxSmIA9oRKHvZFCjD0anOO8ACJqvMHmkT1rX8q9\
                u+zJPZ2qbL2SFAC8N4CTPcVmJ74B6iY++5TVvT37DT2AqY49brgUvolhQz7Qfyq+LXrhPemOVT1xy/692btuPsY7Y7414ik+0sBBvAtKUb2Vmyc+\
                O3yDvi44Tj4fhvm9IrEAvXKoVT71oHW+aF1lPmGHLr4aVaU80c4CPhdldL54KI8+d8xkvlNyxD3CZ7o9Eq8+vpwrlD7Q84O+h0w5Ps5XFTzoLDu9\
                8uRVvn4uGD4Ayek8c8EdvuyMPz7gaG++h6lnPk+27r3F84C84gsXPmNUSL6K2Fw+EsWAvp5sCD7xWwO9w39Dvi82Qj5R+ou+vfglPnTOyL36Usi7\
                kZqLPf4gab5k/nY+i8Jevubi6z3bHwm5E9fWvRRlbj6In3W+qcUzPpQJX77nfSM+JHXmPDFmfb4KjJ4+FRCuvSNZRr5c+Co+9NbkOwTQi77nr2A+\
                lm1PvEyIsb7D0ZQ+RXT+PbWMfr4/1D0+J8chPRpsp76w9i0+5EOxvIp/p77dX7E9n9N5PjF9ob6lvY0+nJgJPsjnOb505dY9lG1RPg==
                """,
            .oceanSurf: """
                ppzbucRvy7uOgM26kgjcPCdn8zw7gjy9NkW5vUmp2bv1lyA+YFHlPYmS+b28Tjm+9bqRPOd2Vz7fxfc9pY7Tvdwkh77jD1E8S43CPuOXtD0I9s29\
                0UiZvspFKD10GXA+48zuPbXH8LxiWEe+zX+KO2OHZT6ViC4+h8NcvgESY75pT6U8taqOPloFQj5VURu+xJuTvjs0Fb18MIU+N2OsPdxyJr62wYW+\
                7+fGvGRITj6i+wo+Z10Gvh4DY77b7BU9g7liPrndDD4g3dm99ZlhvuToIDxOrGQ+dxYuPodYIL4OQ22+GWYAPYPObT5Dfgc+uHERvgu0bb4VrEC8\
                mbqHPp7LLj5C39u9bI+CvhHGR7yVrYM+eakXPvYyF76qEXS+/G5UvHmifz4qLQE+d4Ulvlg4bb6jJXM8j+5mPnDICD6g7kC+nUF8vhJ8+bncp10+\
                IFwTPqH1CL6Jmny+opjxuqNxdj6YmRY+L2sRvjkNg75Yea27YdtGPnAMFz4Uhx2+I86MvnxM8LvIxXY+rkWAPu+9K774Oj++AXh+PWIyPj78rQM+\
                Umstvi4Hgr5HNdC9h0Z4Pq9+tDyjigm+WPg/votSGL4M8DA+DitXPkcANr4tPWi+crjRPUzgeT5lqyI+xv05vvZVjr6Vg7G4mx20PhoLUz5kqR+6\
                7mmlu45Dljskxgo9UOJjvO9NhL1p2RG91vmrPSOKoz39Tru9DpYFvnwszTwn3Xk+asCCvTWykr4Se/+9vUkPPh3axT2ZZoy+lVSTvkQPOT4Ib1I+\
                x6q3vTUHZr5lOxC9CPpNPoRcID4QlRu+WDYfvngDvj1QbGQ+kWG5vfwkPr6YpZo9ZJdIPpIO+D2rylW+MgMMvrePTT4R7Uw+7HC5vbc/cr6HQ1w9\
                wzSFPpQ2yTxhA4u+QKnzveaaRD6iHEI+1/0GvpaEgL6enr49ps2XPkuTxjzPLFK+6GzvvYF+Sj7h6Sk+ctUkvvc1YL7kZqs9HJWGPmCMILxZ+nS+\
                JQfBvRdATz6AhvA9VbEsvoAsX77h8JU9ig15Pp83RrxzBnC+eAUYvf3TdD6SNhg+5zM4vgbaTb4TrQo+Gmx6PryrDr3sFoe+JlEMvdG0gz527uw9\
                5hdHvvVEIr4Quw8+jI1wPj82d73oFoq+Ri5gOlVLZT6Our89eo5avhRDH752+SY+/FtdPmNB+b3xYnu+Vj5vO/EuhT6SxQo9uVeCvkbcJ773cyA+\
                AgtDPsSv+72BgCC+N9waPZxSxj4QMv68sH6QvsUlFz62tHk+tth9PtpIjL4p55y+8zuZPYkmWT7SwSM+bMpGvthMTL12yA0+5L5KPg==
                """,
            .sleep: """
                iEVUvTdsFT4e8Rc84K7ivWeLTj4EZJC+oyQBPnRS3zwz4Qu+pFBTPtTDh77Q0fY9GKLdPC913L1MXFc+cDhGvh4XGz4VpQm8ovqtvek0Oz6cxSe+\
                73fqPVWRJDrotOy9iqcPPo9zHr560OM9upJFvMHDrL3N3zg+bpYNvgLCZT0KSWS887PFvbcCBT4r4R++GYC3PXNqj7tEb5K99WwFPmMMAb6HlVA9\
                zTsQvGZXaL2mGAI+u7zXvck+fz2Qipc851Ncvb0R3j1zI9O9zTxGPdMxP7xFFXu9JCilPd9Hm72ZfnM9GJS9O5DeSL0s1mw9cWObvcIQ3jw4Nbe7\
                C20tvXCOfT0AbFW9KaQbPQDmUDy2Rgy9hk87PaGdUr39Afk8KI3aO0Hr4bwdcBI90P0MvR5xozyFlf05kVSNvC9pDT1I8Qi9AVpxPE6N07rxspq8\
                lVjwPKmbtbyEIXg8MhkyOh1yYLwSAsE8XOumvO80Gjwzox870DQNvK+sWTxGwYC8b5/7Oy9IkrraZ5K7d3ogPMtmL7wIGNs7zPG8ObNlpLtbwMI7\
                Zo7bu9FSVDtBxjq6kmsUu0bldjsEfiy7J3zLOgsIGbijOJO62qfKOkAMlroMrDU6O2Xito+dpLmF0a45ftVauYCafjhT2Ao2Op1UtgAAAABBlF69\
                Hp4RPd/KPz5DSpe+vurRPff5Fj6D9VK+WE4bPh2YNz1Gxy++zX1jPmbq6b0ioQK+CEo1Pv5KEb6x3ne91tNcPpQtLL5eBRU8FVwePi46Hb6rB6k9\
                s0TuPYQqK76ZmNc9ekfrPPOXIL7cjQw+1F8cvAuoyr2ETDI+nMGbvZ/Rnbwg+yI+/6PuvUNK6LriONQ94wjVvb6CJj02bE09A9j7vdb4kD0N2is9\
                f6PWvREB0j2pONe8RdOavbW3zj3MJja91aMXvZc3pT27zn+9ZPefOrp2sT2baY69j4WRPJ9WVz1X46W9KqcaPc6H5zzclV29UmYZPQmIQLv8DD+9\
                cQt3PSd5irzpPb28vwMmPSak07wi40y8lt8+PTpfMr1Qsho70I/rPEuYN73vBLE8FPN0PARuBb0LMdA86UjGOjEB2byVteQ8ln9hu9GOrLz0+Mg8\
                /rdlvCFD5bvtbbQ88JtzvDAHjjopY4s8OCCgvLrlATzltyU8pmtivOiVIDzkSNI62bQSvN49KTwH6BG7hr6uu5xAHTzoELS70PmGu8mp0juLgZS7\
                yLeFutZcTTuSppG7J6hCOudc3TpZhy+7Qk2aOsHOYzodoZ66EHhwOsjflLnFnRa6oL3yOYdTULkjHfO46oTeOMd9zrf/bSa1AAAAAA==
                """,
            .wake: """
                PDn9vZLfEj5LZVu7K5bvvRlcWD6Lema+wVv5PXVuKDvzDDm+LVRrPiCZbr6Akhs+HPzRu5A8Dr4BSXM+eE9lvoU9JT6nkjM9q0bZvTR5dT5jCoe+\
                9XUBPkvAYT3auSy+KKRwPi0LZb64cCo+o54AvZAqBr4iIHs+RVpqvs6JFj4i1LO7K8AJvsDhfD7692i+pQskPka2mzs67Ba+h3uCPumugr5tpy8+\
                yzsjPSdzLL4EqHs+XxRKvmolOT616gA8whb0vRKCcj67w02+A1L1PSOxTzsGQAy+olGWPrmzcr6XgT0+uAIAPVHaGL4pr3U+XFF/vurgKz7pP/k7\
                WtwMvn6LRT73G4C+ps0cPo4WZLwFxOK9r4GDPuOEdb44qSw+TDLdvHWpCL5zGn8++neEvtKQsD17Mfi8Wy4UvgtJbD46j2m+6n4uPsx6Tbzaaum9\
                T3RVPm5ZTb66uwo+M2/Ru+7lCr6WanY+QCeIvhyhAz4OkUU91cMPvunmmD6Lo4K+WtsmPkb1obztoQa+Lw+PPlPBar7J1SU+uSAwvQJByb16yW4+\
                8ZR9vpbE7j2Ge5C68hHTvVU+aj6VvoS+fz0oPtDJjbxnefu9BSBgPsWGgb5Gmgg+UXW8vEeH/r0HMO897SytvcNEuzzk6Hc77HgHuwAAAAA4qRQ+\
                lgiVvm00cz4RnTC+VN5aPiNBIL5lHsE9CDVmPWUMIr7gx1g+2PWzvbhfer61GcQ9/xJpPunahj4Ehwc+4XlBPtQTfj5tUuQ8CRVVvpxXXj4N0EG+\
                EgmDPj05IL7XuZO+wM8Ovn/okr7UjRK+8g03Po7gIb474Xk+lm8IvraThb5dbV++hPrRvX01iD7v6YG+/qVFPkO/ez6sFWI+B519PlMEQL72fh0+\
                NdqFvpaovb38bhy+wq1QvgLXXT4/uGy+LEdFPV1obz2N/bO93sjnvW5W0D0QOyU+y7ZQPZSa8j3sdRg+/8ngvXidzb2Lh9I9fW/QvK2Jib7BQ3M+\
                9irxva1Vmb5VNnq+qp1APQc8sz0ua0899eElvgy0Sr5hKL09IByiPY84gTvG0ny+kKRYvr4zUb7obzI9RuqePHy+aT6936G95DECvkM0Dz0eE14+\
                dHBXvm6RCT5HDVI+XSxQPvGLWj7CdeM9yK08vuS4dT7Co/q9lA5RvhtkFr5eNTi+WbRuvpc4pb2tH4U+LPp/vr1PWz7AjmS8FP6Ivk5Ovr0Jm649\
                U0+sPZksrTwbkda9WcSFviE0S72bPX0+HyGovWABSb4v0no+k0JAvkgppz1iKzM9B30Zvn6k/z3/17G9oss4PKiktTmJtFO7AAAAAA==
                """,
        ],
    ]
}
