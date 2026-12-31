import SwiftUI
import WalletCore

/// 크게 보여주는 금액. 통화를 고를 수 있으면 오른쪽에 버튼이, 바꾼 금액이 있으면 바로 아래에 나온다.
struct AmountHeadline: View {
    /// 금액 위의 말.
    let label: String
    let input: AmountInput
    let style: TypeStyle
    /// 금액이 길어서 `style`로는 다 들어가지 않을 때.
    let longStyle: TypeStyle
    /// 말과 금액 사이.
    let spacing: CGFloat
    /// 속이 빈 숫자로 보여줄지. 사기 전에 확인에서 오늘 몫을 넘을 때만 쓴다.
    var isHollow = false
    var conversion: Conversion?
    /// 없으면 통화 버튼을 두지 않는다.
    var pickCurrency: ((Currency) -> Void)?

    /// "대비 증가"를 켰으면 속을 비우지 않는다.
    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(label)
                .typeStyle(.body)
                .foregroundStyle(Palette.secondaryText)
                .accessibilityHidden(true)
            HStack(spacing: Spacing.blocks) {
                ViewThatFits(in: .horizontal) {
                    amount(style)
                    amount(longStyle)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(label) \(input.text)")
                Spacer(minLength: 0)
                if let pickCurrency {
                    CurrencyMenu(currency: input.currency, pick: pickCurrency)
                }
            }
            .padding(.top, spacing)
            if let conversion {
                ConversionLine(conversion: conversion)
                    .padding(.top, Spacing.tight)
            }
        }
    }

    private func amount(_ style: TypeStyle) -> some View {
        Text(input.text)
            .typeStyle(style)
            .amountFits()
            .foregroundStyle(input.amount == 0 ? Palette.placeholder : Palette.text)
            .hollow(isHollow && contrast == .standard)
    }
}

// MARK: 통화 고르기

private struct CurrencyMenu: View {
    let currency: Currency
    let pick: (Currency) -> Void

    var body: some View {
        Menu {
            ForEach(Currency.allCases, id: \.self) { choice in
                Toggle(isOn: Binding(get: { choice == currency }, set: { _ in pick(choice) })) {
                    Text(choice.name)
                    Text(choice.country)
                }
            }
        } label: {
            HStack(spacing: Spacing.aboveCaption) {
                Text(currency.name)
                    .typeStyle(.button)
                Image(systemName: "chevron.down")
                    .font(.system(size: Size.menuChevron, weight: .bold))
            }
            .foregroundStyle(Palette.text)
            .padding(.leading, Spacing.box)
            .padding(.trailing, Spacing.blocks)
            .frame(minHeight: Size.touch)
            .background(Palette.softSurface, in: Capsule())
            .contentShape(Capsule())
        }
        .menuOrder(.fixed)
        .buttonStyle(.plain)
        .fixedSize()
        .accessibilityLabel("통화 바꾸기, 지금은 \(currency.name)")
    }
}

// MARK: 바꾼 금액

/// 다른 통화로 넣은 금액 아래의 말.
struct Conversion: Equatable {
    /// "약 6,100엔"
    let title: String
    /// "오늘 환율"
    var detail: String?
}

private struct ConversionLine: View {
    let conversion: Conversion

    var body: some View {
        // 한 줄에 다 들어가지 않으면 뒤의 말을 아랫줄로 내린다.
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .firstTextBaseline, spacing: Spacing.near) { texts }
            VStack(alignment: .leading, spacing: 0) { texts }
        }
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private var texts: some View {
        Text.sentence(conversion.title)
            .typeStyle(.rowAmount)
            .foregroundStyle(Palette.text)
        if let detail = conversion.detail {
            Text.sentence(detail)
                .typeStyle(.caption)
                .foregroundStyle(Palette.caption)
        }
    }
}

extension WalletModel {
    /// 넣은 금액이 가계부 통화로 얼마인지 알려주는 말. 가계부 통화로 넣었으면 `nil`.
    /// - Parameters:
    ///   - verb: "기록해요"처럼, 아직 금액을 넣지 않았을 때 쓸 말.
    ///   - withoutRate: 환율을 받지 못했을 때 무엇을 하면 되는지.
    func conversion(of input: AmountInput, on day: Day, verb: String, withoutRate: String)
        -> Conversion?
    {
        guard let request = rateRequest(for: input, on: day) else { return nil }
        guard input.amount > 0 else { return Conversion(title: "\(currency.toward) 바꿔서 \(verb)") }
        guard let (rate, isFinal) = rates.rate(from: input.currency, to: currency, on: day) else {
            return receiving.contains(request)
                ? Conversion(title: "환율을 받는 중이에요")
                : Conversion(title: "환율을 아직 못 받았어요", detail: withoutRate)
        }
        return Conversion(
            title: "약 \(rate.convert(input.amount).text(currency))",
            detail: isFinal
                ? "\(day.text(today: today)) 환율"
                : "\(rate.day.text(today: today)) 환율로 먼저 계산했어요")
    }

    /// 이 금액에 필요한 환율. 가계부 통화로 넣었으면 `nil`.
    func rateRequest(for input: AmountInput, on day: Day) -> RateRequest? {
        input.currency == currency
            ? nil : RateRequest(from: input.currency, to: currency, day: day)
    }
}
