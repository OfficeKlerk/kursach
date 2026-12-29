using System.Text.Json.Nodes;
using Microsoft.OpenApi;
using Microsoft.OpenApi.Reader;

internal static class ApiDocumentation
{
    // Parse the same versioned document used for Swift generation, once per dev host.
    public static async Task MapDocumentation(this WebApplication app)
    {
        await using var source = typeof(Program).Assembly.GetManifestResourceStream("StuddyBuddy.openapi.yaml")
            ?? throw new InvalidOperationException("Missing embedded API contract.");
        var settings = new OpenApiReaderSettings();
        settings.AddYamlReader();
        var (document, diagnostics) = await OpenApiDocument.LoadAsync(source, "yaml", settings);
        if (document == null) throw new InvalidOperationException("Missing OpenAPI document.");
        if (diagnostics?.Errors.Count > 0)
            throw new InvalidOperationException("Invalid OpenAPI contract: " + string.Join("; ", diagnostics.Errors));

        // Try it out must use the current server and port, including local Compose.
        document.Servers = [new OpenApiServer { Url = "/" }];
        var full = await document.SerializeAsJsonAsync(OpenApiSpecVersion.OpenApi3_0);
        var live = JsonNode.Parse(full)!;
        var paths = live["paths"]!.AsObject();
        foreach (var (path, entry) in paths.ToArray())
        {
            var item = entry!.AsObject();
            foreach (var (method, operation) in item.ToArray())
                if (HttpMethods.Contains(method) && operation?["x-implemented"]?.GetValue<bool>() != true)
                    item.Remove(method);
            if (!item.Any(pair => HttpMethods.Contains(pair.Key))) paths.Remove(path);
        }
        live["info"]!["description"] = "Операции, доступные в текущей версии сервера.";
        var json = live.ToJsonString();
        app.MapGet("/swagger/v1/swagger.json", () => Results.Text(json, "application/json"));
        app.MapGet("/swagger/v1/contract.json", () => Results.Text(full, "application/json"));
        app.UseSwaggerUI(options =>
        {
            options.SwaggerEndpoint("./v1/swagger.json", "Доступные операции");
            options.SwaggerEndpoint("./v1/contract.json", "Весь контракт, включая планируемые операции");
        });
    }

    private static readonly HashSet<string> HttpMethods =
        ["get", "post", "put", "delete", "patch", "options", "head", "trace"];
}
