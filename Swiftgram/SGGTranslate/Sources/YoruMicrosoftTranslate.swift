import Foundation
import SwiftSignalKit

private let yoruMicrosoftSession = URLSession(configuration: .ephemeral)

private func yoruMicrosoftLanguage(_ language: String) -> String {
    let code = language.lowercased().replacingOccurrences(of: "_", with: "-").replacingOccurrences(of: "-raw", with: "")
    switch code {
    case "zh", "zh-hans", "zh-cn":
        return "zh-Hans"
    case "zh-hant", "zh-tw":
        return "zh-Hant"
    case "no":
        return "nb"
    case "sr":
        return "sr-Cyrl"
    case "pt-pt", "fr-ca":
        return code
    default:
        return code.components(separatedBy: "-")[0]
    }
}

private func yoruMicrosoftRequest(_ texts: [String], _ language: String) -> Signal<[String], TranslateFetchError> {
    return Signal { subscriber in
        guard let url = URL(string: "https://edge.microsoft.com/translate/translatetext?from=&to=\(language)&isEnterpriseClient=false"), let body = try? JSONSerialization.data(withJSONObject: texts) else {
            subscriber.putError(.network)
            return EmptyDisposable
        }
        var request = URLRequest(url: url, timeoutInterval: 15.0)
        request.httpMethod = "POST"
        request.httpBody = body
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        let task = yoruMicrosoftSession.dataTask(with: request, completionHandler: { data, response, _ in
            guard (response as? HTTPURLResponse)?.statusCode == 200, let data, let items = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]] else {
                subscriber.putError(.network)
                return
            }
            let result = items.compactMap { item in
                return (item["translations"] as? [[String: Any]])?.first?["text"] as? String
            }
            if result.count == texts.count {
                subscriber.putNext(result)
                subscriber.putCompletion()
            } else {
                subscriber.putError(.network)
            }
        })
        task.resume()
        return ActionDisposable {
            task.cancel()
        }
    }
}

public func yoruMicrosoftTranslate(_ text: String, _ toLang: String) -> Signal<String, TranslateFetchError> {
    let lines = text.components(separatedBy: "\n")
    let indices = lines.indices.filter { !lines[$0].trimmingCharacters(in: .whitespaces).isEmpty }
    if indices.isEmpty {
        return .single(text)
    }
    return yoruMicrosoftRequest(indices.map { lines[$0] }, yoruMicrosoftLanguage(toLang))
    |> map { translated -> String in
        var result = lines
        for (index, line) in zip(indices, translated) {
            result[index] = line
        }
        return result.joined(separator: "\n")
    }
}
