using System.Net;
using System.Net.Http.Json;
using System.Text.Json;
using Microsoft.AspNetCore.Routing;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.DependencyInjection;
using Xunit;

namespace StuddyBuddy.Tests;

public sealed partial class ApiTests
{
    private const string Swagger = "/swagger/v1/swagger.json";
    private const string Contract = "/swagger/v1/contract.json";

    [Fact]
    public async Task SwaggerMatchesProductionEndpointsAndIsDevelopmentOnly()
    {
        await using var dev = Server();
        using var browser = dev.CreateClient();
        Assert.Contains("Swagger UI", await browser.GetStringAsync("/swagger/index.html"));
        var live = await browser.GetFromJsonAsync<JsonElement>(Swagger);
        var full = await browser.GetFromJsonAsync<JsonElement>(Contract);
        Assert.Equal("/", live.GetProperty("servers")[0].GetProperty("url").GetString());
        Assert.True(full.GetProperty("paths").TryGetProperty("/api/v1/auth/login", out _));

        await using var production = Server(environment: "Production");
        using var client = production.CreateClient();
        foreach (var url in new[] { Swagger, Contract, "/swagger/index.html" })
            Assert.Equal(HttpStatusCode.NotFound, (await client.GetAsync(url)).StatusCode);

        var actual = production.Services.GetRequiredService<EndpointDataSource>().Endpoints.OfType<RouteEndpoint>()
            .SelectMany(endpoint => endpoint.Metadata.GetRequiredMetadata<IHttpMethodMetadata>().HttpMethods
                .Select(method => $"{method} {endpoint.RoutePattern.RawText} {endpoint.Metadata.GetMetadata<IEndpointNameMetadata>()?.EndpointName}"));
        var documented = from path in live.GetProperty("paths").EnumerateObject()
                         from operation in path.Value.EnumerateObject()
                         where operation.Value.TryGetProperty("operationId", out _)
                         select $"{operation.Name.ToUpperInvariant()} {path.Name} {operation.Value.GetProperty("operationId").GetString()}";
        Assert.Equal(actual.Order(), documented.Order());
    }

    [Fact]
    public async Task RealResponsesMatchDeclaredStatusContentAndRequiredFields()
    {
        await using var server = Server();
        using var client = server.CreateClient();
        var spec = await client.GetFromJsonAsync<JsonElement>(Swagger);
        var paths = spec.GetProperty("paths");
        const string modes = "/api/v1/study-modes";
        var parameters = paths.GetProperty(modes).GetProperty("get").GetProperty("parameters").EnumerateArray()
            .ToDictionary(p => p.GetProperty("name").GetString()!, p => p.GetProperty("schema"));
        var limit = parameters["limit"];
        var min = limit.GetProperty("minimum").GetInt32();
        var max = limit.GetProperty("maximum").GetInt32();
        Assert.Equal(20, limit.GetProperty("default").GetInt32());
        Assert.Equal(256, parameters["cursor"].GetProperty("maxLength").GetInt32());

        foreach (var path in new[] { "/health", "/health/live", "/health/ready" }) await Check(path, 200);
        await Check(modes, 200);
        await Check(modes, 200, $"?limit={min}");
        await Check(modes, 200, $"?limit={max}");
        await Check(modes, 400, $"?limit={min - 1}");
        await Check(modes, 400, $"?limit={max + 1}");
        await Check(modes, 400, "?cursor=!");
        await using var db = Context();
        await db.Database.ExecuteSqlRawAsync("DROP TABLE \"StudyModes\" CASCADE");
        await Check(modes, 500);
        await Check("/health/ready", 503);
        await Check("/health", 503);

        async Task Check(string path, int status, string query = "")
        {
            using var response = await client.GetAsync(path + query);
            Assert.Equal(status, (int)response.StatusCode);
            var operation = paths.GetProperty(path).GetProperty("get");
            var declared = Resolve(operation.GetProperty("responses").GetProperty(status.ToString()));
            var media = declared.GetProperty("content").GetProperty(response.Content.Headers.ContentType!.MediaType!);
            var payload = await response.Content.ReadFromJsonAsync<JsonElement>();
            CheckFields(Resolve(media.GetProperty("schema")), payload);
            if (status >= 400) Assert.Equal(status, payload.GetProperty("status").GetInt32());
        }

        JsonElement Resolve(JsonElement value) => value.TryGetProperty("$ref", out var reference)
            ? reference.GetString()!.Split('/').Skip(1).Aggregate(spec, (node, key) => node.GetProperty(key))
            : value;
    }

    // The three response models in v1 use objects, arrays, integers and nullable strings.
    private static void CheckFields(JsonElement schema, JsonElement value)
    {
        if (value.ValueKind == JsonValueKind.Null)
        {
            Assert.True(schema.GetProperty("nullable").GetBoolean());
            return;
        }
        switch (schema.GetProperty("type").GetString())
        {
            case "object":
                Assert.Equal(JsonValueKind.Object, value.ValueKind);
                if (schema.TryGetProperty("required", out var required))
                    foreach (var name in required.EnumerateArray()) Assert.True(value.TryGetProperty(name.GetString()!, out _));
                foreach (var property in value.EnumerateObject())
                    if (schema.TryGetProperty("properties", out var properties) && properties.TryGetProperty(property.Name, out var item))
                        CheckFields(item, property.Value);
                    else if (schema.TryGetProperty("additionalProperties", out var extra) && extra.ValueKind == JsonValueKind.Object)
                        CheckFields(extra, property.Value);
                break;
            case "array":
                foreach (var item in value.EnumerateArray()) CheckFields(schema.GetProperty("items"), item);
                break;
            case "string":
                Assert.Equal(JsonValueKind.String, value.ValueKind);
                if (schema.TryGetProperty("minLength", out var min)) Assert.True(value.GetString()!.Length >= min.GetInt32());
                if (schema.TryGetProperty("enum", out var allowed)) Assert.Contains(allowed.EnumerateArray(), v => v.GetString() == value.GetString());
                break;
            case "integer": Assert.True(value.TryGetInt64(out _)); break;
            default: Assert.Fail($"Unhandled schema: {schema}"); break;
        }
    }
}
