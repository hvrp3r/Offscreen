using DotNet.Testcontainers.Builders;
using DotNet.Testcontainers.Containers;
using DotNet.Testcontainers.Images;

namespace Offscreen.Infrastructure.Tests.Sources;

public sealed class SambaFixture : IAsyncLifetime
{
    private IFutureDockerImage? _image;
    private IContainer? _container;

    public string? Unavailable { get; private set; }

    public string Uri => $"smb://127.0.0.1:{_container!.GetMappedPublicPort(445)}/media";

    public async ValueTask InitializeAsync()
    {
        try
        {
            _image = new ImageFromDockerfileBuilder()
                .WithDockerfileDirectory(Path.Combine(AppContext.BaseDirectory, "Sources", "Samba"))
                .Build();
            await _image.CreateAsync();

            _container = new ContainerBuilder(_image)
                .WithPortBinding(445, assignRandomHostPort: true)
                .WithWaitStrategy(Wait.ForUnixContainer().UntilInternalTcpPortIsAvailable(445))
                .Build();
            await _container.StartAsync();
        }
        catch (DockerUnavailableException exception) when (Environment.GetEnvironmentVariable("CI") is null)
        {
            Unavailable = exception.Message;
        }
    }

    public async ValueTask DisposeAsync()
    {
        if (_container is not null) await _container.DisposeAsync();
        if (_image is not null) await _image.DisposeAsync();
    }
}
