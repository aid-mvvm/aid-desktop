import Foundation
import SampleClientCoreBindings

public enum SampleTransportMode: String, CaseIterable, Sendable, Equatable {
    case success
    case empty
    case error
}

public struct BundledSampleTransport: Sendable {
    public init() {}

    public func execute(_ request: ApiRequest, mode: SampleTransportMode) -> ApiResponse {
        if mode == .error {
            return makeResponse(
                effectId: request.effectId,
                status: 503,
                body: #"{"error":"Service unavailable"}"#
            )
        }

        let path = request.path.split(separator: "?", maxSplits: 1).first.map(String.init) ?? request.path

        if path == "/items" {
            if mode == .empty {
                return makeResponse(effectId: request.effectId, status: 200, body: "[]")
            }
            let body = """
            [{"id":"item-1","title":"First Item","subtitle":"First sample item"},\
            {"id":"item-2","title":"Second Item","subtitle":"Second sample item"},\
            {"id":"item-3","title":"Third Item","subtitle":"Third sample item"}]
            """
            return makeResponse(effectId: request.effectId, status: 200, body: body)
        }

        if path.hasPrefix("/items/") {
            let id = String(path.dropFirst("/items/".count))
            switch id {
            case "item-1":
                return makeResponse(
                    effectId: request.effectId,
                    status: 200,
                    body: #"{"id":"item-1","title":"First Item","subtitle":"First sample item","body":"Details for item-1"}"#
                )
            case "item-2":
                return makeResponse(
                    effectId: request.effectId,
                    status: 200,
                    body: #"{"id":"item-2","title":"Second Item","subtitle":"Second sample item","body":"Details for item-2"}"#
                )
            case "item-3":
                return makeResponse(
                    effectId: request.effectId,
                    status: 200,
                    body: #"{"id":"item-3","title":"Third Item","subtitle":"Third sample item","body":"Details for item-3"}"#
                )
            default:
                return makeResponse(
                    effectId: request.effectId,
                    status: 404,
                    body: #"{"error":"Not found"}"#
                )
            }
        }

        return makeResponse(
            effectId: request.effectId,
            status: 404,
            body: #"{"error":"Not found"}"#
        )
    }

    private func makeResponse(effectId: EffectId, status: UInt16, body: String) -> ApiResponse {
        ApiResponse(
            effectId: effectId,
            status: status,
            headers: [Header(name: "content-type", value: "application/json")],
            body: Data(body.utf8)
        )
    }
}
