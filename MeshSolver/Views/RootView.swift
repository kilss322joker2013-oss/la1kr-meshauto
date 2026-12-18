import SwiftUI

struct RootView: View {
    @EnvironmentObject private var store: AppStore
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        ZStack {
            DesignTokens.bg.ignoresSafeArea()

            ParticleCanvasView(
                effect: store.theme.effect,
                intensity: store.theme.effectIntensity,
                speed: store.theme.animSpeed,
                warpBoost: store.canvasWarpBoost,
                accent: store.theme.accent.color
            )

            VStack(spacing: 0) {
                TopStatusCapsule(
                    connected: store.meshConnected,
                    lessonActive: store.currentLessonInfo().0 != nil,
                    accent: store.theme.accent.color
                ) {
                    store.showMeshLogin = true
                }
                .padding(.top, 8)
                .padding(.bottom, 6)

                tabContent
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .blur(
                        radius: store.isTabBlurring
                            ? store.theme.blurStrength
                            : 0
                    )
                    .id(store.selectedTab)
                    .transition(
                        .asymmetric(
                            insertion: .move(
                                edge: store.tabDirection >= 0 ? .trailing : .leading
                            ).combined(with: .opacity),
                            removal: .move(
                                edge: store.tabDirection >= 0 ? .leading : .trailing
                            ).combined(with: .opacity)
                        )
                    )
            }

            VStack {
                Spacer()
                HStack {
                    Spacer()
                    SideMeshTab(
                        isSyncing: store.isSyncingMesh,
                        accent: store.theme.accent.color
                    ) {
                        store.triggerMeshSync()
                    }
                }
                Spacer()
            }

            VStack {
                Spacer()
                if let toast = store.statusToast {
                    Text(toast)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)
                        .background(Color.black.opacity(0.92))
                        .clipShape(Capsule())
                        .overlay(
                            Capsule()
                                .strokeBorder(
                                    store.theme.accent.color.opacity(0.7),
                                    lineWidth: 1
                                )
                        )
                        .padding(.bottom, 6)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }

                FloatingDockView(
                    selectedTab: store.selectedTab,
                    accent: store.theme.accent.color,
                    onColor: store.theme.accent.onColor,
                    onSelect: { store.selectTab($0) },
                    onAdd: {
                        store.editingHomework = nil
                        store.showAddHomework = true
                    }
                )
            }

            RadarScanOverlay(
                isActive: store.isSyncingMesh,
                accent: store.theme.accent.color
            )
        }
        .animation(.spring(response: 0.34, dampingFraction: 0.85), value: store.statusToast)
        .sheet(isPresented: $store.showAssistant) {
            AssistantSheetView()
                .environmentObject(store)
        }
        .sheet(isPresented: $store.showAddHomework) {
            AddHomeworkSheetView(editing: store.editingHomework)
                .environmentObject(store)
        }
        .sheet(item: $store.selectedHomework) { item in
            HomeworkDetailSheetView(item: item)
                .environmentObject(store)
        }
        .sheet(isPresented: $store.showMeshLogin) {
            MeshLoginSheetView()
                .environmentObject(store)
        }
        .onAppear {
            store.startMeshAutoSync()
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                store.startMeshAutoSync()
            } else if phase == .background {
                store.stopMeshAutoSync()
            }
        }
    }

    @ViewBuilder
    private var tabContent: some View {
        switch store.selectedTab {
        case .wall:
            WallView()
        case .homework:
            HomeworkView()
        case .lessons:
            LessonsView()
        case .grades:
            GradesView()
        case .style:
            StyleView()
        }
    }
}