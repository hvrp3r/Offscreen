using System.Text.Json;
using System.Text.Json.Serialization;

namespace Offscreen.Api;

[JsonSourceGenerationOptions(JsonSerializerDefaults.Web)]
[JsonSerializable(typeof(HealthResponse))]
[JsonSerializable(typeof(IEnumerable<ContentSourceResponse>))]
[JsonSerializable(typeof(Offscreen.Application.Content.ContentCollection[]))]
[JsonSerializable(typeof(Offscreen.Application.Content.ContentPage))]
[JsonSerializable(typeof(Offscreen.Application.Content.PlayableMedia))]
[JsonSerializable(typeof(PairRequest))]
[JsonSerializable(typeof(PairResponse))]
[JsonSerializable(typeof(PairingStatusResponse))]
[JsonSerializable(typeof(IEnumerable<DeviceResponse>))]
[JsonSerializable(typeof(AddSourceRequest))]
[JsonSerializable(typeof(TestSourceRequest))]
[JsonSerializable(typeof(ListSharesRequest))]
[JsonSerializable(typeof(Offscreen.Application.Sources.ShareList))]
[JsonSerializable(typeof(string))]
[JsonSerializable(typeof(SourceResponse))]
[JsonSerializable(typeof(IEnumerable<SourceResponse>))]
[JsonSerializable(typeof(Offscreen.Application.Scanning.ScanResult))]
[JsonSerializable(typeof(IEnumerable<MovieResponse>))]
[JsonSerializable(typeof(MovieDetailResponse))]
[JsonSerializable(typeof(IEnumerable<SeriesResponse>))]
[JsonSerializable(typeof(IEnumerable<AlbumResponse>))]
[JsonSerializable(typeof(Offscreen.Application.Catalog.SeriesDetail))]
[JsonSerializable(typeof(Offscreen.Application.Catalog.AlbumDetail))]
[JsonSerializable(typeof(IReadOnlyList<Offscreen.Application.Catalog.ArtistSummary>))]
[JsonSerializable(typeof(Offscreen.Application.Catalog.ArtistDetail))]
[JsonSerializable(typeof(IReadOnlyList<Offscreen.Application.Catalog.TrackItem>))]
[JsonSerializable(typeof(IReadOnlyList<Offscreen.Application.Scanning.RecentItem>))]
internal sealed partial class ApiJsonContext : JsonSerializerContext;
