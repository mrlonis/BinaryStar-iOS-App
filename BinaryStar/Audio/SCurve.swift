//
//  SCurve.swift
//  BinaryStar
//

/// Goes from 0 to 1 as `position` does, starting and finishing gently.
nonisolated func sCurve(_ position: Double) -> Double {
    position * position * (3 - 2 * position)
}
