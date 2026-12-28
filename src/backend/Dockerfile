FROM mcr.microsoft.com/dotnet/sdk:10.0 AS build
WORKDIR /source
COPY src/backend/StuddyBuddy.Api.csproj ./src/backend/
RUN dotnet restore src/backend/StuddyBuddy.Api.csproj
COPY contracts/openapi.yaml ./contracts/
COPY src/backend/ ./src/backend/
RUN dotnet publish src/backend/StuddyBuddy.Api.csproj --no-restore -c Release -o /out

FROM mcr.microsoft.com/dotnet/aspnet:10.0
WORKDIR /app
COPY --from=build /out/ ./
RUN mkdir /app/storage && chown "$APP_UID" /app/storage
USER $APP_UID
ENTRYPOINT ["dotnet", "StuddyBuddy.Api.dll"]
