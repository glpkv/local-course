import SwiftUI
import UniformTypeIdentifiers

struct CourseSidebarView: View {
    @ObservedObject var library: CourseLibraryStore
    @Binding var isImporterPresented: Bool

    @State private var isDropTargeted = false
    @State private var isFolderEditorPresented = false
    @State private var folderName = ""
    @State private var folderToRename: CourseFolder?
    @State private var folderPendingDeletion: CourseFolder?
    @State private var collapsedFolderIDs: Set<CourseFolder.ID> = []
    @State private var isUnfiledCollapsed = false

    var body: some View {
        VStack(spacing: 0) {
            header

            DropImportView(
                isTargeted: isDropTargeted,
                isImporting: library.isImporting,
                onOpen: { isImporterPresented = true }
            )
            .padding(.horizontal, 14)
            .padding(.bottom, 12)
            .onDrop(of: [UTType.fileURL.identifier], isTargeted: $isDropTargeted, perform: handleDrop)

            if let errorMessage = library.errorMessage {
                Text(errorMessage)
                    .font(.caption)
                    .foregroundStyle(.red)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 14)
                    .padding(.bottom, 8)
            }

            List(selection: $library.selectedCourseID) {
                let unfiledCourses = library.courses(in: nil)
                if !unfiledCourses.isEmpty {
                    Section {
                        if !isUnfiledCollapsed {
                            ForEach(unfiledCourses) { course in
                                courseRow(course)
                            }
                        }
                    } header: {
                        unfiledHeader(courseCount: unfiledCourses.count)
                    }
                }

                ForEach(library.folders) { folder in
                    let folderCourses = library.courses(in: folder.id)
                    Section {
                        if !collapsedFolderIDs.contains(folder.id) {
                            if folderCourses.isEmpty {
                                Text("Пустая папка")
                                    .font(.subheadline)
                                    .foregroundStyle(.tertiary)
                                    .padding(.leading, 32)
                                    .padding(.vertical, 4)
                            } else {
                                ForEach(folderCourses) { course in
                                    courseRow(course)
                                }
                            }
                        }
                    } header: {
                        folderHeader(folder, courseCount: folderCourses.count)
                    }
                }
            }
            .overlay {
                if library.courses.isEmpty && library.folders.isEmpty {
                    ContentUnavailableView(
                        "Курсов пока нет",
                        systemImage: "shippingbox",
                        description: Text("Перетащите ZIP-пакет SCORM, AICC, xAPI или cmi5.")
                    )
                    .padding()
                }
            }
        }
        .navigationTitle("Local Course")
        .alert(folderToRename == nil ? "Новая папка" : "Переименовать папку", isPresented: $isFolderEditorPresented) {
            TextField("Название", text: $folderName)
            Button(folderToRename == nil ? "Создать" : "Сохранить") {
                if let folderToRename {
                    library.rename(folderToRename, to: folderName)
                } else {
                    library.createFolder(named: folderName)
                }
                self.folderToRename = nil
                folderName = ""
            }
            Button("Отмена", role: .cancel) {
                folderToRename = nil
                folderName = ""
            }
        }
        .confirmationDialog(
            "Удалить папку «\(folderPendingDeletion?.name ?? "")»?",
            isPresented: Binding(
                get: { folderPendingDeletion != nil },
                set: { if !$0 { folderPendingDeletion = nil } }
            ),
            titleVisibility: .visible
        ) {
            Button("Удалить папку", role: .destructive) {
                if let folderPendingDeletion {
                    library.delete(folderPendingDeletion)
                }
                folderPendingDeletion = nil
            }
            Button("Отмена", role: .cancel) {
                folderPendingDeletion = nil
            }
        } message: {
            Text("Курсы останутся в библиотеке и будут перемещены в раздел «Без папки».")
        }
    }

    private var header: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text("Библиотека")
                    .font(.headline)
                Text("\(library.courses.count) \(AppLocalization.string(library.courses.count == 1 ? "курс" : "курсов"))")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Spacer()

            Button {
                folderToRename = nil
                folderName = ""
                isFolderEditorPresented = true
            } label: {
                Label("Новая папка", systemImage: "folder.badge.plus")
            }
            .labelStyle(.iconOnly)
            .help("Создать папку")

            Button {
                isImporterPresented = true
            } label: {
                Label("Открыть ZIP", systemImage: "plus")
            }
            .labelStyle(.iconOnly)
            .help("Открыть ZIP-архив курса")
        }
        .padding(14)
    }

    private func unfiledHeader(courseCount: Int) -> some View {
        HStack(spacing: 10) {
            Button {
                withAnimation(.easeInOut(duration: 0.16)) {
                    isUnfiledCollapsed.toggle()
                }
            } label: {
                HStack(spacing: 10) {
                    Image(systemName: isUnfiledCollapsed ? "chevron.right" : "chevron.down")
                        .font(.caption.weight(.semibold))
                        .frame(width: 12)

                    Image(systemName: "tray.fill")
                        .font(.system(size: 19, weight: .semibold))
                        .frame(width: 24)

                    Text("Без папки")
                        .font(.headline)

                    Spacer()

                    Text("\(courseCount)")
                        .font(.subheadline.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(isUnfiledCollapsed ? "Развернуть папку" : "Свернуть папку")
            .help(isUnfiledCollapsed ? "Развернуть папку" : "Свернуть папку")
        }
        .foregroundStyle(.primary)
        .frame(minHeight: 46)
        .padding(.vertical, 3)
        .textCase(nil)
        .contentShape(Rectangle())
            .dropDestination(for: String.self) { items, _ in
                moveCourses(items, to: nil)
            }
    }

    private func folderHeader(_ folder: CourseFolder, courseCount: Int) -> some View {
        let isCollapsed = collapsedFolderIDs.contains(folder.id)

        return HStack(spacing: 10) {
            Button {
                withAnimation(.easeInOut(duration: 0.16)) {
                    toggleFolder(folder.id)
                }
            } label: {
                HStack(spacing: 10) {
                    Image(systemName: isCollapsed ? "chevron.right" : "chevron.down")
                        .font(.caption.weight(.semibold))
                        .frame(width: 12)

                    Image(systemName: "folder.fill")
                        .font(.system(size: 20, weight: .semibold))
                        .frame(width: 24)

                    Text(folder.name)
                        .font(.headline)
                        .lineLimit(1)

                    Spacer()

                    Text("\(courseCount)")
                        .font(.subheadline.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(isCollapsed ? "Развернуть папку" : "Свернуть папку")
            .accessibilityValue(Text(folder.name))
            .help(isCollapsed ? "Развернуть папку" : "Свернуть папку")

            Menu {
                Button {
                    folderToRename = folder
                    folderName = folder.name
                    isFolderEditorPresented = true
                } label: {
                    Label("Переименовать", systemImage: "pencil")
                }

                Button(role: .destructive) {
                    folderPendingDeletion = folder
                } label: {
                    Label("Удалить папку", systemImage: "trash")
                }
            } label: {
                Image(systemName: "ellipsis.circle")
                    .font(.system(size: 18))
            }
            .menuStyle(.borderlessButton)
            .fixedSize()
        }
        .foregroundStyle(.primary)
        .frame(minHeight: 46)
        .padding(.vertical, 3)
        .textCase(nil)
        .contentShape(Rectangle())
        .dropDestination(for: String.self) { items, _ in
            moveCourses(items, to: folder.id)
        }
    }

    private func toggleFolder(_ folderID: CourseFolder.ID) {
        if collapsedFolderIDs.contains(folderID) {
            collapsedFolderIDs.remove(folderID)
        } else {
            collapsedFolderIDs.insert(folderID)
        }
    }

    private func courseRow(_ course: Course) -> some View {
        CourseRowView(course: course)
            .tag(course.id)
            .draggable(course.id.uuidString)
            .contextMenu {
                Menu {
                    Button {
                        library.move(course, to: nil)
                    } label: {
                        Label("Без папки", systemImage: "tray")
                    }
                    .disabled(course.folderID == nil)

                    Divider()

                    ForEach(library.folders) { folder in
                        Button {
                            library.move(course, to: folder.id)
                        } label: {
                            Label(folder.name, systemImage: "folder")
                        }
                        .disabled(course.folderID == folder.id)
                    }
                } label: {
                    Label("Переместить", systemImage: "folder")
                }
                .disabled(library.folders.isEmpty)

                Divider()

                Button(role: .destructive) {
                    library.delete(course)
                } label: {
                    Label("Удалить курс", systemImage: "trash")
                }
            }
    }

    private func moveCourses(_ items: [String], to folderID: CourseFolder.ID?) -> Bool {
        var moved = false
        for item in items {
            guard let id = UUID(uuidString: item), let course = library.course(with: id) else { continue }
            library.move(course, to: folderID)
            moved = true
        }
        return moved
    }

    private func handleDrop(_ providers: [NSItemProvider]) -> Bool {
        var accepted = false

        for provider in providers where provider.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) {
            accepted = true
            provider.loadItem(forTypeIdentifier: UTType.fileURL.identifier, options: nil) { item, _ in
                let url: URL?
                if let itemURL = item as? URL {
                    url = itemURL
                } else if let data = item as? Data {
                    url = URL(dataRepresentation: data, relativeTo: nil)
                } else {
                    url = nil
                }

                guard let url, url.pathExtension.lowercased() == "zip" else {
                    return
                }

                Task { @MainActor in
                    library.importCourses(from: [url])
                }
            }
        }

        return accepted
    }
}

private struct DropImportView: View {
    let isTargeted: Bool
    let isImporting: Bool
    let onOpen: () -> Void

    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: isImporting ? "arrow.triangle.2.circlepath" : "tray.and.arrow.down")
                .font(.system(size: 28, weight: .medium))
                .symbolEffect(.pulse, isActive: isImporting)

            Text(isImporting ? "Импортирую курс..." : "Перетащите ZIP сюда")
                .font(.headline)

            Button {
                onOpen()
            } label: {
                Label("Выбрать архив", systemImage: "folder")
            }
            .buttonStyle(.bordered)
        }
        .frame(maxWidth: .infinity, minHeight: 136)
        .background(isTargeted ? Color.accentColor.opacity(0.16) : Color.secondary.opacity(0.08))
        .overlay {
            RoundedRectangle(cornerRadius: 8)
                .strokeBorder(isTargeted ? Color.accentColor : Color.secondary.opacity(0.25), style: StrokeStyle(lineWidth: 1.5, dash: [6]))
        }
        .clipShape(RoundedRectangle(cornerRadius: 8))
    }
}

private struct CourseRowView: View {
    let course: Course

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(course.displayTitle)
                .font(.subheadline.weight(.semibold))
                .lineLimit(2)

            Text(course.originalFileName)
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)

            if let version = course.scormVersionHint {
                Text(version)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 4)
    }
}
