using System.Text.Json;
using System.Text.RegularExpressions;

namespace Offscreen.Extensions.Manifests;

// Applies sdk/schemas/manifest.schema.json, so the published schema is the rule the core enforces.
// Only the keywords that schema uses are implemented, and any other one is refused.
internal static class ManifestSchema
{
    private static readonly JsonElement Root = Load();

    public static List<string> Validate(JsonElement manifest)
    {
        var errors = new List<string>();
        Check(Root, manifest, "manifest", errors);
        return errors;
    }

    internal static void Check(JsonElement schema, JsonElement value, string path, List<string> errors)
    {
        foreach (var keyword in schema.EnumerateObject())
        {
            var rule = keyword.Value;
            switch (keyword.Name)
            {
                case "$schema" or "$id" or "title" or "description":
                    break;
                case "type":
                    if (!HasType(value, rule.GetString()!))
                    {
                        errors.Add($"{path} must be of type {rule.GetString()}.");
                        return;
                    }

                    break;
                case "required":
                    foreach (var name in rule.EnumerateArray())
                    {
                        if (!value.TryGetProperty(name.GetString()!, out _))
                        {
                            errors.Add($"{path}.{name.GetString()} is required.");
                        }
                    }

                    break;
                case "properties":
                    foreach (var property in value.EnumerateObject())
                    {
                        if (rule.TryGetProperty(property.Name, out var child))
                        {
                            Check(child, property.Value, $"{path}.{property.Name}", errors);
                        }
                    }

                    break;
                case "additionalProperties" when rule.ValueKind == JsonValueKind.False:
                    var known = schema.GetProperty("properties");
                    foreach (var property in value.EnumerateObject())
                    {
                        if (!known.TryGetProperty(property.Name, out _))
                        {
                            errors.Add($"{path}.{property.Name} is not a manifest field.");
                        }
                    }

                    break;
                case "items":
                    var index = 0;
                    foreach (var item in value.EnumerateArray())
                    {
                        Check(rule, item, $"{path}[{index++}]", errors);
                    }

                    break;
                case "enum":
                    if (!rule.EnumerateArray().Any(allowed => JsonElement.DeepEquals(allowed, value)))
                    {
                        errors.Add($"{path} must be one of {rule.GetRawText()}.");
                    }

                    break;
                case "pattern":
                    // $ also matches before a final line feed, so the whole value must be consumed.
                    var text = value.GetString()!;
                    if (Regex.Match(text, rule.GetString()!, RegexOptions.CultureInvariant, TimeSpan.FromSeconds(1))
                            is not { Success: true } match || match.Length != text.Length)
                    {
                        errors.Add($"{path} is not in the expected format.");
                    }

                    break;
                case "minLength":
                    if (value.GetString()!.Length < rule.GetInt32())
                    {
                        errors.Add($"{path} is too short.");
                    }

                    break;
                case "maxLength":
                    if (value.GetString()!.Length > rule.GetInt32())
                    {
                        errors.Add($"{path} is longer than {rule.GetInt32()} characters.");
                    }

                    break;
                case "minItems":
                    if (value.GetArrayLength() < rule.GetInt32())
                    {
                        errors.Add($"{path} needs at least {rule.GetInt32()} entries.");
                    }

                    break;
                case "maxItems":
                    if (value.GetArrayLength() > rule.GetInt32())
                    {
                        errors.Add($"{path} has more than {rule.GetInt32()} entries.");
                    }

                    break;
                case "uniqueItems" when rule.ValueKind == JsonValueKind.True:
                    var raw = value.EnumerateArray().Select(item => item.GetRawText()).ToList();
                    if (raw.Distinct(StringComparer.Ordinal).Count() != raw.Count)
                    {
                        errors.Add($"{path} has duplicate entries.");
                    }

                    break;
                default:
                    throw new NotSupportedException($"Schema keyword '{keyword.Name}' is not implemented.");
            }
        }
    }

    private static bool HasType(JsonElement value, string type) => type switch
    {
        "object" => value.ValueKind == JsonValueKind.Object,
        "array" => value.ValueKind == JsonValueKind.Array,
        "string" => value.ValueKind == JsonValueKind.String,
        _ => throw new NotSupportedException($"Schema type '{type}' is not implemented."),
    };

    private static JsonElement Load()
    {
        using var stream = typeof(ManifestSchema).Assembly.GetManifestResourceStream("manifest.schema.json")!;
        using var document = JsonDocument.Parse(stream);
        return document.RootElement.Clone();
    }
}
