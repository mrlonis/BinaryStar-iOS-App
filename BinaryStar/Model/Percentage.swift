//
//  Percentage.swift
//  BinaryStar
//

import Foundation

nonisolated extension Double {
    /// A level from 0 to 1 as a percentage, such as "20%".
    var percentText: String { formatted(.percent.precision(.fractionLength(0))) }
}
