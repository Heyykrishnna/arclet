import QuickLookThumbnailing
import SwiftUI
import UniformTypeIdentifiers

struct ShelfPage: View {
  let workspace: Workspace
  let accent: Color
  @ViewState private var target: FileDropTarget?
  @Environment(\.notchFeedback) private var feedback
  @Environment(\.colorScheme) private var scheme
  @Environment(\.notchReducedMotion) private var reducedMotion
  @Environment(\.accessibilityReduceMotion) private var systemReducedMotion

  private var motion: Animation? {
    reducedMotion || systemReducedMotion ? nil : .spring(NotchMotion.control)
  }

  private var storeColor: Color {
    scheme == .light
      ? Color(red: 0.09, green: 0.39, blue: 0.30)
      : Color(red: 0.63, green: 0.90, blue: 0.72)
  }

  private var convertColor: Color {
    scheme == .light
      ? Color(red: 0.09, green: 0.34, blue: 0.55)
      : Color(red: 0.63, green: 0.80, blue: 1)
  }

  var body: some View {
    HStack(spacing: 9) {
      Card(tint: accent) {
        VStack(alignment: .leading, spacing: 7) {
          HStack {
            Text(target == .store ? "Release to store" : "Store")
              .font(.system(size: 13, weight: .semibold)).foregroundStyle(storeColor)
            Spacer()
            if !workspace.files.isEmpty {
              GlyphButton(icon: "trash", title: "Clear shelf", size: 22) {
                workspace.clearShelf()
              }
            }
            GlyphButton(icon: "plus", title: "Add files", color: accent) { workspace.chooseFiles() }
          }
          if workspace.files.isEmpty {
            EmptyPane(
              icon: "tray.and.arrow.down", title: "Drop files or folders",
              detail: "Keep them on the shelf for later.")
            ActionButton(title: "Browse files", icon: "folder") { workspace.chooseFiles() }
              .frame(maxWidth: .infinity)
          } else {
            ScrollView {
              VStack(spacing: 4) {
                ForEach(workspace.files) { item in
                  fileRow(item).transition(.opacity)
                }
              }
              .padding(.horizontal, 4)
              .padding(.vertical, 3)
            }
          }
        }
        .animation(motion, value: workspace.files.map(\.id))
      }
      .modifier(dropZone(.store, color: storeColor))
      Card {
        VStack(alignment: .leading, spacing: 9) {
          Text(target == .convert ? "Release to convert" : "Convert")
            .font(.system(size: 13, weight: .semibold)).foregroundStyle(convertColor)
          converter
        }
      }
      .modifier(dropZone(.convert, color: convertColor))
    }
    .animation(
      reducedMotion || systemReducedMotion ? nil : .spring(NotchMotion.control), value: target
    )
    .onChange(of: target) { _, target in
      if target != nil { feedback(.dropTarget) }
    }
  }

  private func dropZone(_ destination: FileDropTarget, color: Color) -> ShelfDropZone {
    ShelfDropZone(destination: destination, activeTarget: $target, color: color) { providers in
      FileDrop.accept(providers) { urls in
        workspace.receiveFiles(urls, at: destination)
        if !urls.isEmpty { feedback(.selection) }
      }
    }
  }

  private func fileRow(_ item: ShelfItem) -> some View {
    let url = item.url
    let values = try? url.resourceValues(forKeys: [.fileSizeKey, .isDirectoryKey])
    let exists = FileManager.default.fileExists(atPath: url.path)
    let subtitle: String? =
      if !exists {
        "Unavailable"
      } else if values?.isDirectory == true {
        "Folder"
      } else if let size = values?.fileSize {
        ByteCountFormatter.string(fromByteCount: Int64(size), countStyle: .file)
      } else {
        nil
      }
    return HStack(spacing: 5) {
      Button {
        if !NSWorkspace.shared.open(url) { workspace.announce("This item is unavailable.") }
      } label: {
        HStack(spacing: 7) {
          ShelfThumbnail(url: url, exists: exists)
          VStack(alignment: .leading, spacing: 2) {
            Text(url.lastPathComponent).font(.system(size: 11, weight: .medium)).lineLimit(1)
            if let subtitle {
              Text(subtitle).font(.system(size: 9)).foregroundStyle(Ink.secondary)
            }
          }
          Spacer(minLength: 1)
        }
        .frame(height: 30).contentShape(Rectangle())
      }.buttonStyle(SurfaceButton(restingGlass: false)).disabled(!exists)
        .onDrag {
          guard let provider = NSItemProvider(contentsOf: url) else {
            return NSItemProvider(object: url as NSURL)
          }
          provider.registerObject(url as NSURL, visibility: .all)
          return provider
        }
      GlassMenu(
        title: "Actions for \(url.lastPathComponent)", icon: "ellipsis",
        choices: [
          GlassChoice(title: "Copy file", icon: "doc.on.doc", disabled: !exists) {
            workspace.copyFile(url)
          },
          GlassChoice(title: "Copy path", icon: "link", disabled: !exists) {
            workspace.copy(url.path)
          },
          GlassChoice(title: "Show in Finder", icon: "folder", disabled: !exists) {
            NSWorkspace.shared.activateFileViewerSelecting([url])
          },
          GlassChoice(title: "AirDrop", icon: "airplayaudio", disabled: !exists) { airDrop(url) },
          GlassChoice(
            title: "Convert…", icon: "arrow.left.arrow.right",
            disabled: !exists || OutputFormat.available(for: url).isEmpty
          ) {
            workspace.converter.select(url)
          },
          GlassChoice(title: "Remove from shelf", icon: "xmark", destructive: true) {
            workspace.removeFile(item.id)
          },
        ]
      )
    }.padding(.horizontal, 5)
      .background(Color.white.opacity(0.043), in: RoundedRectangle(cornerRadius: 7))
  }

  private var converter: some View {
    VStack(alignment: .leading, spacing: 7) {
      let conversion = workspace.converter
      if let source = conversion.source {
        Text(source.lastPathComponent).font(.system(size: 13, weight: .semibold)).lineLimit(1)
        let formats = OutputFormat.available(for: source)
        if conversion.running {
          ProgressView().controlSize(.small)
          ActionButton(title: "Cancel") { conversion.cancel() }
        } else if !formats.isEmpty {
          Text("Save as").font(.system(size: 10)).foregroundStyle(Ink.secondary)
          HStack(spacing: 5) {
            ForEach(formats) { format in
              ActionButton(title: format.rawValue) { conversion.start(format) }
            }
          }
        }
        if let result = conversion.result {
          ActionButton(title: "Show converted file", icon: "checkmark.circle", tint: accent) {
            NSWorkspace.shared.activateFileViewerSelecting([result])
          }
        }
        if let message = conversion.message {
          Text(message).font(.system(size: 10)).foregroundStyle(Ink.secondary).lineLimit(3)
        }
        Spacer(minLength: 0)
      } else {
        EmptyPane(
          icon: "arrow.left.arrow.right", title: "Drop one file to convert",
          detail: "Choose an output format after dropping.")
      }
      ActionButton(title: "Choose file", icon: "doc.badge.plus") { conversion.choose() }
        .disabled(conversion.running)
    }
    .animation(motion, value: workspace.converter.source)
  }

  private func airDrop(_ url: URL) {
    guard let service = NSSharingService(named: .sendViaAirDrop),
      service.canPerform(withItems: [url])
    else {
      workspace.announce("AirDrop is unavailable for this item.")
      return
    }
    service.perform(withItems: [url])
  }
}

private struct ShelfDropZone: ViewModifier {
  let destination: FileDropTarget
  @Binding var activeTarget: FileDropTarget?
  let color: Color
  let receive: ([NSItemProvider]) -> Bool

  private var targeted: Bool { activeTarget == destination }

  func body(content: Content) -> some View {
    content
      .background {
        RoundedRectangle(cornerRadius: 16, style: .continuous)
          .fill(targeted ? color.opacity(0.17) : .clear)
      }
      .overlay {
        RoundedRectangle(cornerRadius: 16, style: .continuous)
          .strokeBorder(targeted ? color.opacity(0.82) : .clear, lineWidth: 2)
          .allowsHitTesting(false)
      }
      .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
      .onDrop(
        of: [UTType.fileURL],
        isTargeted: Binding(
          get: { targeted },
          set: { active in
            if active { activeTarget = destination } else if targeted { activeTarget = nil }
          }
        ), perform: receive)
  }
}

private struct ShelfThumbnail: View {
  let url: URL
  let exists: Bool
  @ViewState private var preview: NSImage?
  @Environment(\.notchSnapshot) private var snapshot

  var body: some View {
    Image(nsImage: preview ?? NSWorkspace.shared.icon(forFile: url.path))
      .resizable()
      .interpolation(.high)
      .scaledToFill()
      .frame(width: 22, height: 22)
      .clipShape(RoundedRectangle(cornerRadius: 4))
      .accessibilityHidden(true)
      .task(id: url) {
        guard exists, !snapshot else { return }
        let request = QLThumbnailGenerator.Request(
          fileAt: url, size: CGSize(width: 44, height: 44), scale: 2,
          representationTypes: .thumbnail)
        let representation = try? await QLThumbnailGenerator.shared.generateBestRepresentation(
          for: request)
        if let image = representation?.nsImage, !Task.isCancelled {
          preview = image
        }
      }
  }
}
