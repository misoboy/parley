import SwiftUI

/// macOS 27 SDK에서는 `@State`가 매크로로도 선언돼 있고, 그 매크로 플러그인(SwiftUIMacros)은 Xcode에만 들어 있다.
/// Command Line Tools만으로 빌드할 수 있도록 속성 래퍼 타입을 직접 가리키는 별칭을 쓴다.
typealias ViewState<Value> = SwiftUI.State<Value>
