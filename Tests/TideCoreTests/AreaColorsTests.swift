import XCTest
@testable import TideCore











final class AreaColorsTests: XCTestCase {



    private let palette: [(word: String, hex: String, onWhite: Double, onBlack: Double)] = [
        ("Blau", "#3366CC", 5.3664, 3.9132),
        ("Orange", "#E07A2F", 3.0024, 6.9943),
        ("Grün", "#2E9E6B", 3.3766, 6.2192),
        ("Violett", "#B5558F", 4.5057, 4.6608),
        ("Rot", "#C8443C", 4.8298, 4.3480),
        ("Türkis", "#2C8C9E", 3.9237, 5.3521),
        ("Gelb", "#C9992B", 2.6007, 8.0749),
        ("Grau", "#6B7280", 4.8345, 4.3438)
    ]



    private let cube: [Int] = (0...15).map { $0 * 17 }

    private func colour(_ hex: String) throws -> TideColor {
        try XCTUnwrap(TideColor(hex: hex), "\(hex) was not read as a colour")
    }



    func test_aHexIsReadWithOrWithoutItsHashAndInEitherCase() throws {
        for written in ["#3366CC", "3366CC", "#3366cc", "3366cc", "#3366Cc"] {
            let read = try colour(written)
            XCTAssertEqual([read.red, read.green, read.blue], [51, 102, 204], written)
            XCTAssertEqual(read.hex, "#3366CC", "\(written) is written back in upper case with its hash")
        }
    }

    func test_aValueThatIsNoSixDigitHexIsNoColour() {



        for written in ["", "#", "#12345", "#1234567", "123", "#GGGGGG", "#12 345", "blau",
                        "#-12345", "##123456"] {
            XCTAssertNil(TideColor(hex: written), written)
        }
    }

    func test_aChannelOutsideTheByteRangeIsClamped() {
        let out = TideColor(red: -5, green: 300, blue: 128)

        XCTAssertEqual(out.hex, "#00FF80", "clamped, never wrapped: 300 is not 44")
    }



    func test_theLuminanceOfBlackAndWhiteAreTheEndsOfTheScale() {
        XCTAssertEqual(TideColor.black.luminance, 0, accuracy: 1e-12)
        XCTAssertEqual(TideColor.white.luminance, 1, accuracy: 1e-12)
    }

    func test_whiteOnBlackIsTwentyOneToOneAndAColourOnItselfIsOne() throws {
        XCTAssertEqual(TideColor.white.contrast(with: .black), 21, accuracy: 1e-9)
        let blue = try colour("#3366CC")
        XCTAssertEqual(blue.contrast(with: blue), 1, accuracy: 1e-12)
    }

    func test_theContrastDoesNotCareWhichColourIsNamedFirst() throws {
        for (_, hex, _, _) in palette {
            let one = try colour(hex)
            XCTAssertEqual(one.contrast(with: .white), TideColor.white.contrast(with: one),
                           accuracy: 1e-12, hex)
            XCTAssertEqual(one.contrast(with: AreaColors.darkPage),
                           AreaColors.darkPage.contrast(with: one), accuracy: 1e-12, hex)
        }
    }

    func test_theEightAreaColoursHaveTheRatiosThatWereMeasured() throws {
        for (word, hex, onWhite, onBlack) in palette {
            let one = try colour(hex)
            XCTAssertEqual(one.contrast(with: .white), onWhite, accuracy: 0.001, word)
            XCTAssertEqual(one.contrast(with: .black), onBlack, accuracy: 0.001, word)
        }
    }



    func test_theTextOnAFillIsWhicheverOfBlackAndWhiteReadsBetter() throws {
        for (word, hex, onWhite, onBlack) in palette {
            let fill = try colour(hex)
            let expected: TideColor = onWhite >= onBlack ? .white : .black

            XCTAssertEqual(AreaColors.text(on: fill), expected, word)
        }

        XCTAssertEqual(try AreaColors.text(on: colour("#C9992B")), .black)
        XCTAssertEqual(try AreaColors.text(on: colour("#3366CC")), .white)
    }

    func test_everyColourOfTheCubeGetsTextThatReachesTheTextRatio() {


        var worst = Double.greatestFiniteMagnitude
        var tooPale: [String] = []
        for r in cube {
            for g in cube {
                for b in cube {
                    let fill = TideColor(red: r, green: g, blue: b)
                    let ratio = AreaColors.text(on: fill).contrast(with: fill)
                    if ratio < AreaColors.textRatio { tooPale.append("\(fill.hex) \(ratio)") }
                    worst = min(worst, ratio)
                }
            }
        }

        XCTAssertEqual(tooPale.count, 0, "first of them: \(tooPale.prefix(3).joined(separator: ", "))")


        XCTAssertEqual(worst, 4.5843, accuracy: 0.001)
    }

    func test_theHardestColoursOfAllAreStillAboveTheTextRatio() throws {






        for hex in ["#CF0DCC", "#2F72DE"] {
            let hard = try colour(hex)
            XCTAssertEqual(hard.contrast(with: .white), 4.58258, accuracy: 0.0001, hex)
            XCTAssertEqual(hard.contrast(with: .black), 4.58258, accuracy: 0.0001, hex)
            XCTAssertGreaterThanOrEqual(AreaColors.text(on: hard).contrast(with: hard),
                                        AreaColors.textRatio, hex)
        }
        let grey = try colour("#757575")
        XCTAssertEqual(grey.contrast(with: .white), 4.6075, accuracy: 0.001)
        XCTAssertEqual(grey.contrast(with: .black), 4.5578, accuracy: 0.001)
    }



    func test_aColourThatAlreadyReadsOnItsPageIsNotChanged() throws {



        let blue = try colour("#3366CC")
        let yellow = try colour("#C9992B")

        XCTAssertEqual(AreaColors.tint(blue, on: AreaColors.lightPage, minRatio: AreaColors.textRatio),
                       blue)
        XCTAssertEqual(AreaColors.tint(yellow, on: AreaColors.darkPage, minRatio: AreaColors.textRatio),
                       yellow)
    }

    func test_aColourTooPaleForTheLightPageIsDarkened() throws {


        let made = AreaColors.tint(try colour("#C9992B"), on: AreaColors.lightPage,
                                   minRatio: AreaColors.textRatio)

        XCTAssertEqual(made.hex, "#8B6A1E")
        XCTAssertEqual(made.contrast(with: AreaColors.lightPage), 4.5042, accuracy: 0.001)
    }

    func test_aColourTooDarkForTheDarkPageIsLightened() throws {

        let made = AreaColors.tint(try colour("#3366CC"), on: AreaColors.darkPage,
                                   minRatio: AreaColors.textRatio)

        XCTAssertEqual(made.hex, "#5882D5")
        XCTAssertEqual(made.contrast(with: AreaColors.darkPage), 4.5120, accuracy: 0.001)
    }

    func test_theFirstShadeThatReadsIsTheOneTaken() throws {




        let yellow = try colour("#C9992B")
        let blue = try colour("#3366CC")

        XCTAssertEqual(AreaColors.tint(yellow, on: AreaColors.lightPage,
                                       minRatio: AreaColors.textRatio),
                       yellow.blended(towards: .black, percent: 31))
        XCTAssertEqual(AreaColors.tint(blue, on: AreaColors.darkPage, minRatio: AreaColors.textRatio),
                       blue.blended(towards: .white, percent: 18))

        XCTAssertEqual(yellow.blended(towards: .black, percent: 30)
                        .contrast(with: AreaColors.lightPage), 4.4235, accuracy: 0.001)
        XCTAssertEqual(blue.blended(towards: .white, percent: 17)
                        .contrast(with: AreaColors.darkPage), 4.4110, accuracy: 0.001)
    }












    func test_aColourThatNeedsOnlyOnePercentGetsTheOnePercentShade() throws {
        let onLight = try colour("#0068F0")
        XCTAssertLessThan(onLight.contrast(with: AreaColors.lightPage), AreaColors.textRatio,
                          "the premise: this colour does not read on the light page as it is")
        XCTAssertEqual(AreaColors.tint(onLight, on: AreaColors.lightPage,
                                       minRatio: AreaColors.textRatio),
                       onLight.blended(towards: .black, percent: 1),
                       "the smallest change that reads is the first step, and it is the one taken")

        let onDark = try colour("#0088D8")
        XCTAssertLessThan(onDark.contrast(with: AreaColors.darkPage), AreaColors.textRatio,
                          "the premise: this colour does not read on the dark page as it is")
        XCTAssertEqual(AreaColors.tint(onDark, on: AreaColors.darkPage,
                                       minRatio: AreaColors.textRatio),
                       onDark.blended(towards: .white, percent: 1),
                       "the same on the dark page, where the blend goes the other way")

        XCTAssertEqual(onLight.contrast(with: AreaColors.lightPage), 4.4402, accuracy: 0.001)
        XCTAssertEqual(onLight.blended(towards: .black, percent: 1)
                        .contrast(with: AreaColors.lightPage), 4.5080, accuracy: 0.001)
        XCTAssertEqual(onDark.contrast(with: AreaColors.darkPage), 4.4670, accuracy: 0.001)
        XCTAssertEqual(onDark.blended(towards: .white, percent: 1)
                        .contrast(with: AreaColors.darkPage), 4.5160, accuracy: 0.001)
    }

    func test_aTintComputedForAWhiteRowDoesNotReadOnTheGreyPage() throws {






        var failed: [String] = []
        for (word, hex, _, _) in palette {
            let shadedForTheRow = AreaColors.tint(try colour(hex), on: .white,
                                                  minRatio: AreaColors.textRatio)
            if shadedForTheRow.contrast(with: AreaColors.lightPage) < AreaColors.textRatio {
                failed.append(word)
            }
        }

        XCTAssertEqual(failed.count, 7, "all but Blau: \(failed.joined(separator: ", "))")
        XCTAssertFalse(failed.contains("Blau"))
    }

    func test_aTintForTheGreyPageAlsoReadsOnAWhiteRow() throws {


        for (word, hex, _, _) in palette {
            let made = AreaColors.tint(try colour(hex), on: AreaColors.lightPage,
                                       minRatio: AreaColors.textRatio)

            XCTAssertGreaterThanOrEqual(made.contrast(with: .white), AreaColors.textRatio, word)
        }
    }

    func test_everyAreaColourGetsATintThatReadsOnBothPages() throws {
        for (word, hex, _, _) in palette {
            let one = try colour(hex)
            for page in [AreaColors.lightPage, AreaColors.darkPage] {
                for ratio in [AreaColors.textRatio, AreaColors.graphicRatio] {
                    let made = AreaColors.tint(one, on: page, minRatio: ratio)
                    XCTAssertGreaterThanOrEqual(made.contrast(with: page), ratio,
                                                "\(word) on \(page.hex) at \(ratio)")
                }
            }
        }
    }

    func test_theGraphicRatioIsReachedEarlierThanTheTextRatio() throws {


        let yellow = try colour("#C9992B")

        let graphic = AreaColors.tint(yellow, on: AreaColors.lightPage,
                                      minRatio: AreaColors.graphicRatio)
        let text = AreaColors.tint(yellow, on: AreaColors.lightPage, minRatio: AreaColors.textRatio)

        XCTAssertEqual(graphic.hex, "#AF8525")
        XCTAssertEqual(text.hex, "#8B6A1E")
        XCTAssertGreaterThan(graphic.luminance, text.luminance,
                             "the easier ratio needs less of the way to black")
    }

    func test_blackAndWhiteThemselvesGetATintForTheOppositePage() {

        XCTAssertEqual(AreaColors.tint(.white, on: AreaColors.lightPage,
                                       minRatio: AreaColors.textRatio).hex, "#6E6E6E")
        XCTAssertEqual(AreaColors.tint(.black, on: AreaColors.darkPage,
                                       minRatio: AreaColors.textRatio).hex, "#858585")
    }

    func test_aBlendOfNothingIsTheColourAndOfEverythingIsTheTarget() throws {
        let yellow = try colour("#C9992B")

        XCTAssertEqual(yellow.blended(towards: .black, percent: 0), yellow)
        XCTAssertEqual(yellow.blended(towards: .black, percent: 100), .black)
        XCTAssertEqual(yellow.blended(towards: .white, percent: 50).hex, "#E4CC95")
        XCTAssertEqual(yellow.blended(towards: .black, percent: -10), yellow, "clamped at 0")
        XCTAssertEqual(yellow.blended(towards: .black, percent: 400), .black, "clamped at 100")
    }

    func test_everyColourOfTheCubeGetsATintThatReadsOnBothPages() {






        var unreadable: [String] = []
        for r in cube {
            for g in cube {
                for b in cube {
                    let one = TideColor(red: r, green: g, blue: b)
                    for page in [AreaColors.lightPage, AreaColors.darkPage] {
                        let made = AreaColors.tint(one, on: page, minRatio: AreaColors.textRatio)
                        if made.contrast(with: page) < AreaColors.textRatio {
                            unreadable.append("\(one.hex) on \(page.hex) -> \(made.hex)")
                        }
                    }
                }
            }
        }

        XCTAssertEqual(unreadable.count, 0,
                       "first of them: \(unreadable.prefix(3).joined(separator: ", "))")
    }
}
