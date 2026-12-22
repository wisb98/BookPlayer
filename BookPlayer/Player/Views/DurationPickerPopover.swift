//
//  DurationPickerPopover.swift
//  BookPlayer
//
//  Created by Pedro Iñiguez on 12/2/26.
//  Copyright © 2026 BookPlayer LLC. All rights reserved.
//

import BookPlayerKit
import SwiftUI

struct NativeDurationPicker: View {
  @Binding var duration: TimeInterval
  
  // Computed properties to translate TimeInterval into hours and minutes
  private var hours: Int {
    Int(duration) / 3600
  }
  
  private var minutes: Int {
    (Int(duration) % 3600) / 60
  }
  
  var body: some View {
    HStack(spacing: 0) {
      // Hours Picker
      Picker("Hours".localized, selection: Binding(
        get: { self.hours },
        set: { newValue in updateDuration(newHours: newValue, newMinutes: self.minutes) }
      )) {
        ForEach(0..<24, id: \.self) { i in
          let text = Measurement(value: Double(i), unit: UnitDuration.hours)
            .formatted(.measurement(width: .wide))
          Text(text).tag(i)
        }
      }
      .pickerStyle(.wheel)
      .clipped()
      
      // Minutes Picker
      Picker("Minutes".localized, selection: Binding(
        get: { self.minutes },
        set: { newValue in updateDuration(newHours: self.hours, newMinutes: newValue) }
      )) {
        ForEach(0..<60, id: \.self) { i in
          let text = Measurement(value: Double(i), unit: UnitDuration.minutes)
            .formatted(.measurement(width: .abbreviated))
          Text(text).tag(i)
        }
      }
      .pickerStyle(.wheel)
      .clipped()
    }
  }
  
  private func updateDuration(newHours: Int, newMinutes: Int) {
    // Convert back to TimeInterval (seconds)
    duration = TimeInterval((newHours * 3600) + (newMinutes * 60))
  }
}

/// The sleep timer options, shown from the player's sleep timer button: a sheet on iPhone, and a popover
/// next to the button on iPad. Presets start at once; the chapter count and custom time are picked first
/// and then started.
struct SleepTimerPanel: View {
  private enum Selection {
    case chapters, custom
  }

  @Environment(\.dismiss) private var dismiss
  @EnvironmentObject private var theme: ThemeViewModel

  /// Chapters from the current one to the end of the book
  let maximumChapters: Int
  /// Listening time until the end of a number of chapters
  let durationDescription: (Int) -> String

  @State private var selection: Selection?
  @State private var chapterCount = 1
  @State private var customDuration: TimeInterval

  init(maximumChapters: Int, durationDescription: @escaping (Int) -> String) {
    self.maximumChapters = max(maximumChapters, 1)
    self.durationDescription = durationDescription
    let stored = UserDefaults.standard.double(forKey: Constants.UserDefaults.customSleepTimerDuration)
    /// Nothing is stored until a custom timer is set once
    self._customDuration = State(initialValue: stored > 0 ? stored : 3600)
  }

  var body: some View {
    ScrollView {
      VStack(spacing: Spacing.S) {
        Text("settings_siri_sleeptimer_title".localized)
          .bpFont(.headline)
          .accessibilityAddTraits(.isHeader)

        if SleepTimer.shared.state != .off {
          Button("intent_sleeptimer_cancel".localized) {
            start(.off)
          }
          .foregroundStyle(theme.linkColor)
        }

        presets

        if SleepTimer.shared.lastActiveState != .off {
          Button {
            start(SleepTimer.shared.lastActiveState)
          } label: {
            valueRow("sleep_last_timer_title".localized, value: description(of: SleepTimer.shared.lastActiveState))
          }
          .buttonStyle(.plain)
        }

        chapterRow
        customRow

        if let selection {
          Button {
            switch selection {
            case .chapters:
              start(.endOfChapters(chapterCount))
            case .custom:
              UserDefaults.standard.set(customDuration, forKey: Constants.UserDefaults.customSleepTimerDuration)
              start(.countdown(customDuration))
            }
          } label: {
            Text("sleep_start_title".localized)
              .fontWeight(.semibold)
              .frame(maxWidth: .infinity)
          }
          .buttonStyle(.glassProminent)
          .controlSize(.large)
          .tint(theme.linkColor)
          /// A zero-length countdown has nothing to time
          .disabled(selection == .custom && customDuration == 0)
        }
      }
      .padding(Spacing.S)
      .padding(.top, Spacing.S)
    }
    .foregroundStyle(theme.primaryColor)
    .frame(minWidth: 320, idealWidth: 380, idealHeight: 600)
    .background(theme.systemBackgroundColor)
    .presentationCompactAdaptation(.sheet)
    .presentationDetents([.fraction(0.75), .large])
    .presentationDragIndicator(.visible)
  }

  private var presets: some View {
    LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 3), spacing: Spacing.S) {
      ForEach(SleepTimer.shared.intervals, id: \.self) { interval in
        Button {
          start(.countdown(interval))
        } label: {
          Text(Measurement(value: interval / 60, unit: UnitDuration.minutes)
            .formatted(.measurement(width: .abbreviated, usage: .asProvided)))
            .bpFont(.body)
            .frame(maxWidth: .infinity, minHeight: 44)
            .overlay(RoundedRectangle(cornerRadius: 10).stroke(theme.separatorColor))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
      }
    }
  }

  private var chapterRow: some View {
    HStack(spacing: Spacing.S) {
      Button {
        selection = .chapters
      } label: {
        VStack(alignment: .leading) {
          Text(chapterTitle(chapterCount))
            .bpFont(.headline)
          if chapterCount > 1 {
            Text("sleep_chapters_includes_title".localized)
              .bpFont(.subheadline)
          }
          if selection == .chapters {
            Text(String.localizedStringWithFormat("sleep_time_description".localized, durationDescription(chapterCount)))
              .bpFont(.subheadline)
          }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
      }
      .buttonStyle(.plain)
      .accessibilityAddTraits(selection == .chapters ? .isSelected : [])

      stepButton("minus", label: "sleep_chapters_remove_title", isDisabled: chapterCount <= 1) {
        chapterCount -= 1
      }
      stepButton("plus", label: "sleep_chapters_add_title", isDisabled: chapterCount >= maximumChapters) {
        chapterCount += 1
      }
    }
    .modifier(SleepTimerRow(isSelected: selection == .chapters))
  }

  private var customRow: some View {
    VStack {
      Button {
        selection = .custom
      } label: {
        valueRowContent("sleep_custom_time_title".localized, value: description(of: .countdown(customDuration)))
      }
      .buttonStyle(.plain)

      if selection == .custom {
        NativeDurationPicker(duration: $customDuration)
          .frame(maxHeight: 180)
      }
    }
    .modifier(SleepTimerRow(isSelected: selection == .custom))
  }

  private func valueRow(_ title: String, value: String) -> some View {
    valueRowContent(title, value: value)
      .modifier(SleepTimerRow(isSelected: false))
  }

  private func valueRowContent(_ title: String, value: String) -> some View {
    HStack {
      Text(title)
        .bpFont(.headline)
      Spacer()
      Text(value)
        .bpFont(.subheadline)
    }
    .contentShape(Rectangle())
  }

  private func stepButton(
    _ icon: String,
    label: String,
    isDisabled: Bool,
    action: @escaping () -> Void
  ) -> some View {
    Button {
      action()
      selection = .chapters
    } label: {
      Image(systemName: icon)
        .frame(width: 44, height: 44)
        .overlay(Circle().stroke(theme.separatorColor))
        .contentShape(Circle())
    }
    .buttonStyle(.plain)
    .disabled(isDisabled)
    .opacity(isDisabled ? 0.4 : 1)
    .accessibilityLabel(label.localized)
    .accessibilityValue(chapterTitle(chapterCount))
  }

  private func chapterTitle(_ count: Int) -> String {
    return count > 1
      ? String.localizedStringWithFormat("sleep_chapters_end_title".localized, count)
      : "sleep_chapter_end_title".localized
  }

  private func description(of state: SleepTimerState) -> String {
    switch state {
    case .off:
      return "sleep_off_title".localized
    case .countdown(let seconds):
      let formatter = DateComponentsFormatter()
      formatter.unitsStyle = .abbreviated
      formatter.allowedUnits = [.hour, .minute]
      return formatter.string(from: seconds) ?? ""
    case .endOfChapters(let count):
      return chapterTitle(count)
    }
  }

  private func start(_ state: SleepTimerState) {
    /// A remembered count can be larger than what this book has left
    if case .endOfChapters(let count) = state {
      SleepTimer.shared.setTimer(.endOfChapters(min(count, maximumChapters)))
    } else {
      SleepTimer.shared.setTimer(state)
    }
    dismiss()
  }
}

private struct SleepTimerRow: ViewModifier {
  @EnvironmentObject private var theme: ThemeViewModel
  let isSelected: Bool

  func body(content: Content) -> some View {
    content
      .padding(Spacing.S)
      .frame(maxWidth: .infinity, minHeight: 64)
      .background(
        RoundedRectangle(cornerRadius: 16)
          .fill(isSelected ? theme.linkColor.opacity(0.15) : theme.secondarySystemBackgroundColor)
      )
      .overlay(
        RoundedRectangle(cornerRadius: 16)
          .stroke(isSelected ? theme.linkColor : .clear, lineWidth: 2)
      )
  }
}
