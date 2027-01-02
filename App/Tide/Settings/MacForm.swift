import SwiftUI








extension View {







    func tideSettingsForm() -> some View {
        #if os(macOS)
        return self.formStyle(.grouped)
        #else
        return self
        #endif
    }






    func tideSheetSize() -> some View {
        #if os(macOS)
        return self.frame(minWidth: 360, minHeight: 420)
        #else
        return self
        #endif
    }
}
