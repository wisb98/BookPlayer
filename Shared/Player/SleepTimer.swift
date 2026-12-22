//
//  SleepTimerManager.swift
//  BookPlayer
//
//  Created by Florian Pichler on 30.03.18.
//  Copyright © 2018 Florian Pichler.
//

import Combine
import Foundation
import UIKit


/// Available sleep timer states
public enum SleepTimerState: Equatable {
  case off
  case countdown(TimeInterval)
  /// Pause at the end of this many chapters, counting the one playing
  case endOfChapters(Int)

  public static let endOfChapter = SleepTimerState.endOfChapters(1)
}

public final class SleepTimer {
  public static let shared = SleepTimer()

  /// Cancellable subscription of the active timer
  private var subscription: AnyCancellable?
  /// Threshold for volume fade event
  private let countDownThreshold: Int = 5

  /// Current time left on the timer
  @Published public var state: SleepTimerState = .off
  /// Last manually set sleep timer
  public private(set) var lastActiveState: SleepTimerState {
    didSet {
      let lastEnabledTimer: Double
      switch lastActiveState {
      case .off:
        lastEnabledTimer = -1
      case .countdown(let timeInterval):
        lastEnabledTimer = timeInterval
      case .endOfChapters(let count):
        /// -2 is one chapter, as stored before counts existed; -3 is two, and so on
        lastEnabledTimer = Double(-1 - count)
      }
      UserDefaults.standard.set(
        lastEnabledTimer,
        forKey: Constants.UserDefaults.lastEnabledTimer
      )
    }
  }
  /// Default available options
  public let intervals: [TimeInterval] = [
    300.0,
    600.0,
    900.0,
    1800.0,
    2700.0,
    3600.0,
  ]

  /// Publisher when the countdown timer reaches the defined threshold
  public var countDownThresholdPublisher = PassthroughSubject<Bool, Never>()
  /// Publisher when the timer ends
  public var timerEndedPublisher = PassthroughSubject<SleepTimerState, Never>()
  /// Publisher when the timer is activated
  public var timerTurnedOnPublisher = PassthroughSubject<SleepTimerState, Never>()

  // MARK: Internals

  private init() {
    let lastTimer = UserDefaults.standard.double(forKey: Constants.UserDefaults.lastEnabledTimer)
    switch lastTimer {
    case ...(-2):
      lastActiveState = .endOfChapters(Int(-lastTimer) - 1)
    case -1, 0:
      lastActiveState = .off
    default:
      lastActiveState = .countdown(lastTimer)
    }
  }

  /// Cancels any ongoing timer, and set the state to `.off`
  private func reset() {
    state = .off
    subscription?.cancel()
    NotificationCenter.default.removeObserver(self, name: .bookEnd, object: nil)
    NotificationCenter.default.removeObserver(self, name: .chapterChange, object: nil)
  }

  /// Periodic function used for the `countdown` case of ``SleepTimerState``
  @objc private func update() {
    guard case .countdown(let interval) = state else { return }

    let timeLeft = interval - 1

    if Int(timeLeft) == countDownThreshold {
      countDownThresholdPublisher.send(true)
    }

    if timeLeft <= 0 {
      self.end()
    } else {
      state = .countdown(timeLeft)
    }
  }

  /// A chapter change only ends the timer on its last chapter. Earlier ones are counted by
  /// ``chapterFinished()``, so skipping or loading a book doesn't use them up
  @objc private func chapterChanged() {
    guard state == .endOfChapter else { return }

    end()
  }

  /// Called when playback itself moves on to the next chapter
  func chapterFinished() {
    guard case .endOfChapters(let count) = state, count > 1 else { return }

    state = .endOfChapters(count - 1)
  }

  /// Called by either the end of `.countdown` when the timer runs out or by `.endOfChapters` when its last chapter or the book has finished
  @objc private func end() {
    timerEndedPublisher.send(state)
    self.reset()
  }

  // MARK: Public methods

  public func setTimer(_ newState: SleepTimerState) {
    /// Always cancel any ongoing timer
    reset()
    state = newState
    lastActiveState = newState

    switch newState {
    case .off:
      break
    case .countdown:
      subscription = Timer.publish(every: 1, on: .main, in: .common)
        .autoconnect()
        .sink { [weak self] _ in
          self?.update()
        }
      timerTurnedOnPublisher.send(newState)
    case .endOfChapters:
      NotificationCenter.default.addObserver(self, selector: #selector(self.chapterChanged), name: .chapterChange, object: nil)
      NotificationCenter.default.addObserver(self, selector: #selector(self.end), name: .bookEnd, object: nil)
      timerTurnedOnPublisher.send(newState)
    }
  }

  public func restartTimer() {
    setTimer(lastActiveState)
  }
}
