import SwiftUI
import SkillsCore

struct RelationshipsView: View {
    @EnvironmentObject private var model: AppModel
    @Binding var selectedSkillID: String?
    @State private var showMissing = false

    private var roots: [SkillRecord] {
        model.relationships.rootManagers(in: model.skills).filter { showMissing || hasInstalledDescendant($0.id, visited: []) }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text("Связи навыков").font(.system(size: 22, weight: .semibold))
                Text("Какие установленные навыки вызывают или упоминают другие навыки в своей документации.")
                    .font(.system(size: 12)).foregroundColor(.secondary)
                Toggle("Показать неустановленные навыки", isOn: $showMissing)
                    .toggleStyle(.checkbox).font(.system(size: 12))
                if roots.isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        Image(systemName: "point.3.connected.trianglepath.dotted").font(.system(size: 28)).foregroundColor(.secondary)
                        Text("Явных связей пока не найдено").font(.system(size: 16, weight: .semibold))
                        Text("Схема появится, когда в документации одного навыка будет указан другой навык.")
                            .font(.system(size: 12)).foregroundColor(.secondary)
                    }.frame(maxWidth: .infinity, minHeight: 260)
                } else {
                    ForEach(roots) { root in
                        VStack(alignment: .leading, spacing: 12) {
                            skillButton(root, isManager: true)
                            children(of: root.id, visited: [root.id])
                        }
                        .padding(16)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Color(NSColor.controlBackgroundColor))
                        .clipShape(RoundedRectangle(cornerRadius: 11))
                    }
                }
                Text("Схема строится по явным ссылкам в SKILL.md. Динамический подбор навыков во время работы в ней не отражается. Пунктирный элемент означает, что упомянутый навык не установлен.")
                    .font(.system(size: 11)).foregroundColor(.secondary).padding(.top, 8)
            }
            .padding(.horizontal, 26).padding(.top, 23).padding(.bottom, 30)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func children(of id: String, visited: Set<String>) -> AnyView {
        AnyView(VStack(alignment: .leading, spacing: 8) {
            ForEach(model.relationships.children(of: id).filter { showMissing || $0.childID != nil }, id: \.childName) { link in
                HStack(alignment: .top, spacing: 10) {
                    Image(systemName: "arrow.turn.down.right").foregroundColor(.secondary).frame(width: 18)
                    VStack(alignment: .leading, spacing: 7) {
                        if let targetID = link.childID, let target = model.skills.first(where: { $0.id == targetID }) {
                            skillButton(target, isManager: !model.relationships.children(of: targetID).isEmpty)
                            if !visited.contains(targetID) {
                                children(of: targetID, visited: visited.union([targetID]))
                                    .padding(.leading, 13)
                                    .overlay(alignment: .leading) { Rectangle().fill(Color.accentColor.opacity(0.25)).frame(width: 1) }
                            } else {
                                Text("Уже показан выше").font(.system(size: 11)).foregroundColor(.secondary)
                            }
                        } else {
                            Text(link.childName + " · не установлен")
                                .font(.system(size: 12)).foregroundColor(.secondary)
                                .padding(.horizontal, 10).padding(.vertical, 7)
                                .overlay(RoundedRectangle(cornerRadius: 7).strokeBorder(style: StrokeStyle(lineWidth: 1, dash: [3, 3])).foregroundColor(.secondary.opacity(0.5)))
                        }
                    }
                }
            }
        })
    }

    private func hasInstalledDescendant(_ id: String, visited: Set<String>) -> Bool {
        guard !visited.contains(id) else { return false }
        let next = visited.union([id])
        for link in model.relationships.children(of: id) {
            if let childID = link.childID {
                if model.skills.contains(where: { $0.id == childID }) || hasInstalledDescendant(childID, visited: next) { return true }
            }
        }
        return false
    }

    private func skillButton(_ skill: SkillRecord, isManager: Bool) -> some View {
        Button { selectedSkillID = skill.id } label: {
            HStack(spacing: 8) {
                Image(systemName: isManager ? "square.stack.3d.up" : "square.grid.2x2")
                Text(skill.name).lineLimit(1)
                if isManager { Text("\(model.relationships.children(of: skill.id).count)").font(.system(size: 10)).foregroundColor(.secondary) }
            }
            .font(.system(size: 12, weight: isManager ? .semibold : .regular))
            .padding(.horizontal, 11).padding(.vertical, 8)
            .foregroundColor(selectedSkillID == skill.id ? Color.accentColor : Color.primary)
            .background(selectedSkillID == skill.id ? Color.accentColor.opacity(0.14) : Color(NSColor.windowBackgroundColor))
            .clipShape(RoundedRectangle(cornerRadius: 7))
            .overlay(RoundedRectangle(cornerRadius: 7).stroke(Color.secondary.opacity(0.2)))
        }
        .buttonStyle(PlainButtonStyle())
        .help(model.summary(for: skill)?.text ?? skill.name)
        .accessibilityLabel("\(skill.name), \(model.categoryPath(for: skill))")
    }
}
