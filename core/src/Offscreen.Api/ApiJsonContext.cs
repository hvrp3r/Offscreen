using System.Text.Json;
using System.Text.Json.Serialization;

namespace Offscreen.Api;

[JsonSourceGenerationOptions(JsonSerializerDefaults.Web)]
[JsonSerializable(typeof(HealthResponse))]
[JsonSerializable(typeof(AddSourceRequest))]
[JsonSerializable(typeof(SourceResponse))]
[JsonSerializable(typeof(IEnumerable<SourceResponse>))]
[JsonSerializable(typeof(Offscreen.Application.Scanning.ScanResult))]
internal sealed partial class ApiJsonContext : JsonSerializerContext;
