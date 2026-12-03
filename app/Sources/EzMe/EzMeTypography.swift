// EzMeTypography.swift
// One type scale for KeyDo: the standard system font, in a few fixed sizes, so every page reads the same.
// Titles 22, section heads 15, row titles 14, body 13, small 12, captions 11, shortcut codes in 13 monospaced.
import SwiftUI

enum KeyDoType {
    static let title = Font.system(size: 22, weight: .semibold)
    static let section = Font.system(size: 15, weight: .semibold)
    static let rowTitle = Font.system(size: 14, weight: .semibold)
    static let body = Font.system(size: 13)
    static let small = Font.system(size: 12)
    static let caption = Font.system(size: 11)
    static let code = Font.system(size: 13, weight: .semibold, design: .monospaced)
}
