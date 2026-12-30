import SwiftUI
import UIKit

// MARK: - 1. Family Profiles Switcher Sheet ("Семейные профили", v3.3.0)

struct FamilyProfilesSheet: View {
    @EnvironmentObject var vm: MainViewModel
    @Environment(\.dismiss) private var dismiss

    @State private var showCreateForm: Bool = false
    @State private var newName: String = ""
    @State private var newIcon: String = "sparkles"
    @State private var newColor: String = "#a855f7"
    @State private var newIsKids: Bool = false
    @State private var newPin: String = ""
    @State private var creating: Bool = false
    @State private var switchingId: String? = nil

    @State private var pinPromptProfile: FamilyProfileItem? = nil
    @State private var pinPromptInput: String = ""
    @State private var pinPromptError: String? = nil
    @State private var pendingDeleteProfile: FamilyProfileItem? = nil

    private let avatarOptions: [(key: String, symbol: String, label: String)] = [
        ("crown", "crown.fill", "Корона"),
        ("sparkles", "sparkles", "Искры"),
        ("star", "star.fill", "Звезда"),
        ("film", "film.fill", "Кино"),
        ("tv", "tv.fill", "ТВ"),
        ("shield", "shield.fill", "Щит"),
        ("flame", "flame.fill", "Огонь"),
        ("person", "person.fill", "Профиль"),
    ]

    private let colorOptions: [String] = [
        "#38bdf8", "#a855f7", "#34d399", "#fbbf24", "#fb7185", "#6366f1",
    ]

    var body: some View {
        NavigationStack {
            LiquidGlassBackdrop {
                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        headerCard

                        if vm.familyProfilesLoading && vm.familyProfiles.isEmpty {
                            HStack {
                                Spacer()
                                ProgressView().tint(PfColors.accent).scaleEffect(1.15)
                                Spacer()
                            }
                            .padding(.vertical, 36)
                        } else {
                            profilesListSection
                        }

                        if let pinTarget = pinPromptProfile {
                            pinPromptCard(for: pinTarget)
                        }

                        if vm.familyProfiles.count < 5 {
                            createProfileSection
                        }
                    }
                    .padding(16)
                    .padding(.bottom, 24)
                }
            }
            .navigationTitle("Семейные профили")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Закрыть") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button {
                        Task { await vm.loadFamilyProfiles() }
                    } label: {
                        Image(systemName: "arrow.clockwise")
                    }
                }
            }
            .alert(
                "Удалить профиль?",
                isPresented: Binding(
                    get: { pendingDeleteProfile != nil },
                    set: { if !$0 { pendingDeleteProfile = nil } }
                ),
                presenting: pendingDeleteProfile
            ) { target in
                Button("Удалить", role: .destructive) {
                    Task {
                        _ = await vm.deleteFamilyProfile(profileId: target.id)
                    }
                    pendingDeleteProfile = nil
                }
                Button("Отмена", role: .cancel) {
                    pendingDeleteProfile = nil
                }
            } message: { target in
                Text("Профиль «\(target.name)» будет удалён без возможности восстановления.")
            }
        }
        .onAppear {
            Task { await vm.loadFamilyProfiles() }
        }
    }

    @ViewBuilder
    private var headerCard: some View {
        LiquidGlassCard(cornerRadius: 20) {
            HStack(spacing: 12) {
                ZStack {
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(
                            LinearGradient(
                                colors: [Color(hexString: "#38BDF8").opacity(0.32), Color(hexString: "#6366F1").opacity(0.32)],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                        .frame(width: 44, height: 44)
                        .overlay(
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .stroke(Color(hexString: "#38BDF8").opacity(0.60), lineWidth: 1)
                        )
                    Image(systemName: "person.2.crop.square.stack.fill")
                        .font(.system(size: 19, weight: .bold))
                        .foregroundStyle(.white)
                }

                VStack(alignment: .leading, spacing: 3) {
                    Text("Профили семьи (\(vm.familyProfiles.count)/5)")
                        .font(.system(size: 15.5, weight: .heavy))
                        .foregroundStyle(.white)
                    Text("Переключайтесь между взрослыми и детскими профилями с защитой PIN-кодом.")
                        .font(.system(size: 12))
                        .foregroundStyle(PfColors.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
            }
            .padding(14)
        }
    }

    @ViewBuilder
    private var profilesListSection: some View {
        VStack(spacing: 10) {
            ForEach(vm.familyProfiles) { prof in
                let isActive = prof.active == true || prof.id == vm.activeFamilyProfileId
                let accentColor = Color(hexString: prof.resolvedColorHex)

                LiquidGlassCard(cornerRadius: 18) {
                    HStack(spacing: 12) {
                        Button {
                            attemptSwitch(to: prof)
                        } label: {
                            HStack(spacing: 12) {
                                ZStack {
                                    Circle()
                                        .fill(accentColor.opacity(0.26))
                                        .frame(width: 48, height: 48)
                                        .overlay(
                                            Circle().stroke(
                                                isActive ? accentColor : Color.white.opacity(0.32),
                                                lineWidth: isActive ? 2 : 1
                                            )
                                        )
                                    Image(systemName: prof.sfSymbolName)
                                        .font(.system(size: 20, weight: .bold))
                                        .foregroundStyle(.white)
                                }

                                VStack(alignment: .leading, spacing: 4) {
                                    HStack(spacing: 6) {
                                        Text(prof.name)
                                            .font(.system(size: 15.5, weight: .bold))
                                            .foregroundStyle(.white)
                                            .lineLimit(1)

                                        if prof.is_main == true {
                                            Text("Основной")
                                                .font(.system(size: 10, weight: .bold))
                                                .foregroundStyle(Color(hexString: "#38BDF8"))
                                                .padding(.horizontal, 7)
                                                .padding(.vertical, 2)
                                                .background(Color(hexString: "#38BDF8").opacity(0.18), in: Capsule())
                                        }
                                    }

                                    HStack(spacing: 6) {
                                        if prof.is_kids == true {
                                            HStack(spacing: 3) {
                                                Image(systemName: "shield.fill")
                                                    .font(.system(size: 10, weight: .bold))
                                                Text("Дети \(prof.age_limit ?? 12)+")
                                                    .font(.system(size: 11, weight: .bold))
                                            }
                                            .foregroundStyle(Color(hexString: "#34D399"))
                                            .padding(.horizontal, 8)
                                            .padding(.vertical, 3)
                                            .background(Color(hexString: "#10B981").opacity(0.18), in: Capsule())
                                        }

                                        if prof.has_pin == true {
                                            HStack(spacing: 3) {
                                                Image(systemName: "lock.fill")
                                                    .font(.system(size: 9.5, weight: .bold))
                                                Text("PIN")
                                                    .font(.system(size: 10.5, weight: .bold))
                                            }
                                            .foregroundStyle(Color(hexString: "#FBBF24"))
                                            .padding(.horizontal, 7)
                                            .padding(.vertical, 3)
                                            .background(Color(hexString: "#FBBF24").opacity(0.16), in: Capsule())
                                        }

                                        if isActive {
                                            HStack(spacing: 3) {
                                                Image(systemName: "checkmark.circle.fill")
                                                    .font(.system(size: 10.5, weight: .bold))
                                                Text("Активен")
                                                    .font(.system(size: 11, weight: .bold))
                                            }
                                            .foregroundStyle(accentColor)
                                        }
                                    }
                                }

                                Spacer(minLength: 4)

                                if switchingId == prof.id {
                                    ProgressView().tint(accentColor).scaleEffect(0.85)
                                } else if !isActive {
                                    Image(systemName: "chevron.right")
                                        .font(.system(size: 13, weight: .bold))
                                        .foregroundStyle(PfColors.textSecondary)
                                }
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)

                        if prof.is_main != true {
                            Button {
                                pendingDeleteProfile = prof
                            } label: {
                                Image(systemName: "trash")
                                    .font(.system(size: 14, weight: .semibold))
                                    .foregroundStyle(Color(hexString: "#FB7185"))
                                    .frame(width: 34, height: 34)
                                    .background(Color(hexString: "#FB7185").opacity(0.14), in: Circle())
                                    .overlay(Circle().stroke(Color(hexString: "#FB7185").opacity(0.35), lineWidth: 0.8))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(13)
                }
                .overlay(
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .stroke(isActive ? accentColor.opacity(0.75) : Color.clear, lineWidth: 1.4)
                )
            }
        }
    }

    @ViewBuilder
    private func pinPromptCard(for target: FamilyProfileItem) -> some View {
        LiquidGlassCard(cornerRadius: 20) {
            VStack(alignment: .leading, spacing: 11) {
                HStack(spacing: 8) {
                    Image(systemName: "lock.shield.fill")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundStyle(Color(hexString: "#FBBF24"))
                    Text("Введите PIN для «\(target.name)»")
                        .font(.system(size: 14.5, weight: .heavy))
                        .foregroundStyle(.white)
                    Spacer()
                    Button {
                        pinPromptProfile = nil
                        pinPromptInput = ""
                        pinPromptError = nil
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 17))
                            .foregroundStyle(PfColors.textSecondary)
                    }
                    .buttonStyle(.plain)
                }

                if let err = pinPromptError, !err.isEmpty {
                    Text(err)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(Color(hexString: "#FB7185"))
                }

                HStack(spacing: 10) {
                    SecureField("4 цифры PIN", text: $pinPromptInput)
                        .keyboardType(.numberPad)
                        .font(.system(size: 16, weight: .bold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 10)
                        .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .stroke(Color(hexString: "#FBBF24").opacity(0.45), lineWidth: 1)
                        )
                        .onChange(of: pinPromptInput) { val in
                            let filtered = String(val.filter(\.isNumber).prefix(4))
                            if filtered != val { pinPromptInput = filtered }
                        }

                    GlassPillButton(title: "Войти", icon: "checkmark", primary: true) {
                        submitPinSwitch(for: target)
                    }
                }
            }
            .padding(14)
        }
    }

    @ViewBuilder
    private var createProfileSection: some View {
        LiquidGlassCard(cornerRadius: 20) {
            VStack(alignment: .leading, spacing: 12) {
                Button {
                    withAnimation(.easeInOut(duration: 0.2)) {
                        showCreateForm.toggle()
                    }
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: showCreateForm ? "minus.circle.fill" : "plus.circle.fill")
                            .font(.system(size: 16, weight: .bold))
                            .foregroundStyle(PfColors.accent)
                        Text("Добавить профиль")
                            .font(.system(size: 15, weight: .bold))
                            .foregroundStyle(.white)
                        Spacer()
                        Image(systemName: showCreateForm ? "chevron.up" : "chevron.down")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundStyle(PfColors.textSecondary)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                if showCreateForm {
                    VStack(alignment: .leading, spacing: 12) {
                        TextField("Имя профиля (например, Дети или Гость)", text: $newName)
                            .font(.system(size: 14.5))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 10)
                            .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .stroke(PfColors.glassBorder, lineWidth: 1)
                            )

                        VStack(alignment: .leading, spacing: 6) {
                            Text("Иконка")
                                .font(.system(size: 12, weight: .bold))
                                .foregroundStyle(PfColors.textSecondary)
                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack(spacing: 8) {
                                    ForEach(avatarOptions, id: \.key) { opt in
                                        let sel = newIcon == opt.key
                                        let c = Color(hexString: newColor)
                                        Button {
                                            newIcon = opt.key
                                        } label: {
                                            ZStack {
                                                Circle()
                                                    .fill(sel ? c.opacity(0.35) : Color.white.opacity(0.08))
                                                    .frame(width: 40, height: 40)
                                                    .overlay(
                                                        Circle().stroke(sel ? c : PfColors.glassBorder, lineWidth: sel ? 1.8 : 0.9)
                                                    )
                                                Image(systemName: opt.symbol)
                                                    .font(.system(size: 16, weight: .bold))
                                                    .foregroundStyle(.white)
                                            }
                                        }
                                        .buttonStyle(.plain)
                                    }
                                }
                            }
                        }

                        VStack(alignment: .leading, spacing: 6) {
                            Text("Цвет капсулы")
                                .font(.system(size: 12, weight: .bold))
                                .foregroundStyle(PfColors.textSecondary)
                            HStack(spacing: 10) {
                                ForEach(colorOptions, id: \.self) { hex in
                                    let sel = newColor == hex
                                    Button {
                                        newColor = hex
                                    } label: {
                                        Circle()
                                            .fill(Color(hexString: hex))
                                            .frame(width: 28, height: 28)
                                            .overlay(
                                                Circle().stroke(.white, lineWidth: sel ? 2.5 : 0)
                                            )
                                            .shadow(color: sel ? Color(hexString: hex).opacity(0.6) : .clear, radius: 6)
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }

                        Toggle(isOn: $newIsKids) {
                            HStack(spacing: 6) {
                                Image(systemName: "shield.fill")
                                    .foregroundStyle(Color(hexString: "#34D399"))
                                Text("Детский профиль (12+)")
                                    .font(.system(size: 13.5, weight: .semibold))
                                    .foregroundStyle(.white)
                            }
                        }
                        .tint(Color(hexString: "#10B981"))

                        SecureField("PIN-код (необязательно, 4 цифры)", text: $newPin)
                            .keyboardType(.numberPad)
                            .font(.system(size: 14))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 10)
                            .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .stroke(PfColors.glassBorder, lineWidth: 1)
                            )
                            .onChange(of: newPin) { val in
                                let filtered = String(val.filter(\.isNumber).prefix(4))
                                if filtered != val { newPin = filtered }
                            }

                        Button {
                            createNewProfile()
                        } label: {
                            HStack(spacing: 6) {
                                if creating {
                                    ProgressView().tint(.white).scaleEffect(0.85)
                                } else {
                                    Image(systemName: "checkmark.circle.fill")
                                        .font(.system(size: 14, weight: .bold))
                                }
                                Text(creating ? "Создаём…" : "Создать профиль")
                                    .font(.system(size: 14.5, weight: .bold))
                            }
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 11)
                            .background(PfColors.accent.opacity(0.88), in: Capsule())
                            .overlay(Capsule().stroke(Color.white.opacity(0.45), lineWidth: 1))
                        }
                        .buttonStyle(.plain)
                        .disabled(creating || newName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }
                    .padding(.top, 4)
                }
            }
            .padding(14)
        }
    }

    private func attemptSwitch(to profile: FamilyProfileItem) {
        let isActive = profile.active == true || profile.id == vm.activeFamilyProfileId
        guard !isActive else { return }
        switchingId = profile.id
        pinPromptError = nil
        Task {
            defer { switchingId = nil }
            let res = await vm.switchFamilyProfile(profileId: profile.id, pin: "")
            if res?.pin_required == true {
                pinPromptProfile = profile
                pinPromptInput = ""
                pinPromptError = res?.error
            } else if res?.ok == true {
                pinPromptProfile = nil
                pinPromptInput = ""
                pinPromptError = nil
            }
        }
    }

    private func submitPinSwitch(for profile: FamilyProfileItem) {
        let cleanPin = pinPromptInput.trimmingCharacters(in: .whitespacesAndNewlines)
        guard cleanPin.count == 4 else {
            pinPromptError = "Введите 4 цифры PIN-кода"
            return
        }
        switchingId = profile.id
        pinPromptError = nil
        Task {
            defer { switchingId = nil }
            let res = await vm.switchFamilyProfile(profileId: profile.id, pin: cleanPin)
            if res?.ok == true {
                pinPromptProfile = nil
                pinPromptInput = ""
                pinPromptError = nil
            } else {
                pinPromptError = res?.error ?? "Неверный PIN-код"
            }
        }
    }

    private func createNewProfile() {
        let cleanName = newName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanName.isEmpty else { return }
        creating = true
        Task {
            defer { creating = false }
            let res = await vm.createFamilyProfile(
                name: cleanName,
                avatarIcon: newIcon,
                avatarColor: newColor,
                isKids: newIsKids,
                ageLimit: newIsKids ? 12 : 0,
                pin: newPin
            )
            if res?.ok == true {
                newName = ""
                newPin = ""
                newIsKids = false
                withAnimation { showCreateForm = false }
            }
        }
    }
}

// MARK: - 2. Shared Watch Clubs Sheet ("Кино-клубы", v3.3.0)

struct WatchClubsSheet: View {
    @EnvironmentObject var vm: MainViewModel
    @Environment(\.dismiss) private var dismiss

    @State private var newClubName: String = ""
    @State private var joinCodeInput: String = ""
    @State private var submittingCreate: Bool = false
    @State private var submittingJoin: Bool = false

    private var currentUserId: String {
        vm.api.userSession.userId
    }

    var body: some View {
        NavigationStack {
            LiquidGlassBackdrop {
                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        headerCard
                        createAndJoinCard

                        if vm.watchClubsLoading && vm.watchClubs.isEmpty {
                            HStack {
                                Spacer()
                                ProgressView().tint(PfColors.accent).scaleEffect(1.15)
                                Spacer()
                            }
                            .padding(.vertical, 32)
                        } else if vm.watchClubs.isEmpty {
                            LiquidGlassCard(cornerRadius: 18) {
                                VStack(spacing: 8) {
                                    Image(systemName: "person.3.fill")
                                        .font(.system(size: 28, weight: .semibold))
                                        .foregroundStyle(Color(hexString: "#A855F7"))
                                    Text("У вас пока нет Кино-клубов")
                                        .font(.system(size: 15, weight: .bold))
                                        .foregroundStyle(.white)
                                    Text("Создайте клуб для друзей или введите код приглашения, чтобы вместе собирать фильмы на вечер и голосовать.")
                                        .font(.system(size: 12.5))
                                        .foregroundStyle(PfColors.textSecondary)
                                        .multilineTextAlignment(.center)
                                }
                                .frame(maxWidth: .infinity)
                                .padding(20)
                            }
                        } else {
                            ForEach(vm.watchClubs) { club in
                                clubCard(club)
                            }
                        }
                    }
                    .padding(16)
                    .padding(.bottom, 28)
                }
            }
            .navigationTitle("Кино-клубы")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Закрыть") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button {
                        Task { await vm.loadWatchClubs() }
                    } label: {
                        Image(systemName: "arrow.clockwise")
                    }
                }
            }
        }
        .onAppear {
            Task { await vm.loadWatchClubs() }
        }
    }

    @ViewBuilder
    private var headerCard: some View {
        LiquidGlassCard(cornerRadius: 20) {
            HStack(spacing: 12) {
                ZStack {
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(
                            LinearGradient(
                                colors: [Color(hexString: "#A855F7").opacity(0.35), Color(hexString: "#6366F1").opacity(0.35)],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                        .frame(width: 44, height: 44)
                        .overlay(
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .stroke(Color(hexString: "#A855F7").opacity(0.60), lineWidth: 1)
                        )
                    Image(systemName: "person.3.fill")
                        .font(.system(size: 18, weight: .bold))
                        .foregroundStyle(.white)
                }

                VStack(alignment: .leading, spacing: 3) {
                    Text("Общие списки на вечер")
                        .font(.system(size: 15.5, weight: .heavy))
                        .foregroundStyle(.white)
                    Text("Добавляйте тайтлы прямо из карточек и голосуйте звёздочкой, что смотреть первым.")
                        .font(.system(size: 12))
                        .foregroundStyle(PfColors.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
            }
            .padding(14)
        }
    }

    @ViewBuilder
    private var createAndJoinCard: some View {
        LiquidGlassCard(cornerRadius: 20) {
            VStack(alignment: .leading, spacing: 12) {
                Text("Создать новый клуб")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(PfColors.textSecondary)
                HStack(spacing: 8) {
                    TextField("Название клуба (например, Пятничное кино)", text: $newClubName)
                        .font(.system(size: 14))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 9)
                        .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .stroke(PfColors.glassBorder, lineWidth: 1)
                        )

                    GlassPillButton(
                        title: submittingCreate ? "…" : "Создать",
                        icon: "plus",
                        primary: true
                    ) {
                        let name = newClubName.trimmingCharacters(in: .whitespacesAndNewlines)
                        let effName = name.isEmpty ? "Кино-клуб на вечер" : name
                        submittingCreate = true
                        Task {
                            defer { submittingCreate = false }
                            if let code = await vm.createWatchClub(name: effName), !code.isEmpty {
                                newClubName = ""
                            }
                        }
                    }
                    .disabled(submittingCreate)
                }

                Divider().overlay(Color.white.opacity(0.12))

                Text("Войти по коду приглашения")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(PfColors.textSecondary)
                HStack(spacing: 8) {
                    TextField("Код клуба (например, CLB4A9F)", text: $joinCodeInput)
                        .textInputAutocapitalization(.characters)
                        .autocorrectionDisabled()
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 9)
                        .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .stroke(PfColors.glassBorder, lineWidth: 1)
                        )

                    GlassPillButton(
                        title: submittingJoin ? "…" : "Войти",
                        icon: "arrow.right.circle.fill",
                        activeTint: Color(hexString: "#10B981")
                    ) {
                        let code = joinCodeInput.trimmingCharacters(in: .whitespacesAndNewlines)
                        guard !code.isEmpty else { return }
                        submittingJoin = true
                        Task {
                            defer { submittingJoin = false }
                            if await vm.joinWatchClub(code: code) {
                                joinCodeInput = ""
                            }
                        }
                    }
                    .disabled(submittingJoin || joinCodeInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
            .padding(14)
        }
    }

    @ViewBuilder
    private func clubCard(_ club: WatchClubItem) -> some View {
        let members = club.members ?? []
        let items = club.items ?? []

        LiquidGlassCard(cornerRadius: 20) {
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .top, spacing: 10) {
                    VStack(alignment: .leading, spacing: 5) {
                        Text(club.displayName)
                            .font(.system(size: 16.5, weight: .heavy))
                            .foregroundStyle(.white)

                        HStack(spacing: 8) {
                            Button {
                                UIPasteboard.general.string = club.code
                                vm.showToast("Код клуба скопирован: \(club.code)")
                            } label: {
                                HStack(spacing: 5) {
                                    Image(systemName: "doc.on.doc")
                                        .font(.system(size: 10.5, weight: .bold))
                                    Text(club.code)
                                        .font(.system(size: 11.5, weight: .heavy, design: .monospaced))
                                }
                                .foregroundStyle(Color(hexString: "#38BDF8"))
                                .padding(.horizontal, 9)
                                .padding(.vertical, 4)
                                .background(Color(hexString: "#38BDF8").opacity(0.16), in: Capsule())
                                .overlay(Capsule().stroke(Color(hexString: "#38BDF8").opacity(0.45), lineWidth: 0.9))
                            }
                            .buttonStyle(.plain)

                            HStack(spacing: 4) {
                                Image(systemName: "person.2.fill")
                                    .font(.system(size: 10.5, weight: .semibold))
                                Text("\(members.count)")
                                    .font(.system(size: 11.5, weight: .bold))
                            }
                            .foregroundStyle(PfColors.textSecondary)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(Color.white.opacity(0.08), in: Capsule())
                        }
                    }

                    Spacer(minLength: 4)

                    Button {
                        Task { await vm.leaveWatchClub(code: club.code) }
                    } label: {
                        Image(systemName: "rectangle.portrait.and.arrow.right")
                            .font(.system(size: 13.5, weight: .semibold))
                            .foregroundStyle(Color(hexString: "#FB7185"))
                            .frame(width: 34, height: 34)
                            .background(Color(hexString: "#FB7185").opacity(0.14), in: Circle())
                            .overlay(Circle().stroke(Color(hexString: "#FB7185").opacity(0.35), lineWidth: 0.8))
                    }
                    .buttonStyle(.plain)
                }

                if !members.isEmpty {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 6) {
                            ForEach(members) { m in
                                HStack(spacing: 4) {
                                    Image(systemName: "person.fill")
                                        .font(.system(size: 9.5, weight: .bold))
                                        .foregroundStyle(Color(hexString: "#A855F7"))
                                    Text(m.displayName)
                                        .font(.system(size: 11, weight: .semibold))
                                        .foregroundStyle(.white.opacity(0.88))
                                }
                                .padding(.horizontal, 8)
                                .padding(.vertical, 4)
                                .background(Color.white.opacity(0.07), in: Capsule())
                            }
                        }
                    }
                }

                Divider().overlay(Color.white.opacity(0.12))

                if items.isEmpty {
                    Text("Список пока пуст — откройте любой фильм, сериал или аниме и нажмите «В Кино-клуб».")
                        .font(.system(size: 12.5))
                        .foregroundStyle(PfColors.textSecondary)
                        .padding(.vertical, 6)
                } else {
                    VStack(spacing: 10) {
                        ForEach(items) { entry in
                            clubTitleRow(clubCode: club.code, entry: entry)
                        }
                    }
                }
            }
            .padding(14)
        }
    }

    @ViewBuilder
    private func clubTitleRow(clubCode: String, entry: WatchClubTitle) -> some View {
        let voted = (entry.votes ?? []).contains(currentUserId)
        let posterUrl = vm.api.resolveImageUrl(entry.poster, width: 220)

        HStack(spacing: 11) {
            Button {
                let catalogItem = entry.toCatalogItem()
                dismiss()
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.18) {
                    vm.openDetail(catalogItem)
                }
            } label: {
                HStack(spacing: 11) {
                    FallbackAsyncImage(primaryUrl: posterUrl, fallbackUrl: nil)
                        .frame(width: 44, height: 64)
                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .stroke(Color.white.opacity(0.20), lineWidth: 0.8)
                        )

                    VStack(alignment: .leading, spacing: 3) {
                        Text(entry.displayTitle)
                            .font(.system(size: 14, weight: .bold))
                            .foregroundStyle(.white)
                            .lineLimit(2)
                            .multilineTextAlignment(.leading)

                        HStack(spacing: 6) {
                            if let yr = entry.year?.value, !yr.isEmpty {
                                Text(yr)
                                    .font(.system(size: 11.5, weight: .semibold))
                                    .foregroundStyle(PfColors.textSecondary)
                            }
                            if let rt = entry.rating?.value, !rt.isEmpty {
                                HStack(spacing: 2) {
                                    Image(systemName: "star.fill")
                                        .font(.system(size: 9.5))
                                        .foregroundStyle(Color(hexString: "#FBBF24"))
                                    Text(rt)
                                        .font(.system(size: 11.5, weight: .bold))
                                        .foregroundStyle(Color(hexString: "#FBBF24"))
                                }
                            }
                        }

                        if let added = entry.added_by, !added.isEmpty {
                            Text("Добавил: \(added)")
                                .font(.system(size: 10.5))
                                .foregroundStyle(PfColors.textSecondary.opacity(0.85))
                                .lineLimit(1)
                        }
                    }
                    Spacer(minLength: 4)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            HStack(spacing: 6) {
                Button {
                    Task { await vm.voteWatchClubTitle(code: clubCode, uid: entry.uid) }
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: voted ? "star.fill" : "star")
                            .font(.system(size: 12, weight: .bold))
                        Text("\(entry.votesCount)")
                            .font(.system(size: 12.5, weight: .heavy))
                            .monospacedDigit()
                    }
                    .foregroundStyle(voted ? Color(hexString: "#FBBF24") : .white)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 7)
                    .background(
                        Capsule().fill(voted ? Color(hexString: "#FBBF24").opacity(0.22) : Color.white.opacity(0.09))
                    )
                    .overlay(
                        Capsule().stroke(voted ? Color(hexString: "#FBBF24").opacity(0.70) : PfColors.glassBorder, lineWidth: 1)
                    )
                }
                .buttonStyle(.plain)

                Button {
                    Task { await vm.removeTitleFromWatchClub(code: clubCode, uid: entry.uid) }
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(PfColors.textSecondary)
                        .frame(width: 28, height: 28)
                        .background(Color.white.opacity(0.07), in: Circle())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(9)
        .background(Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .stroke(Color.white.opacity(0.10), lineWidth: 0.8)
        )
    }
}
