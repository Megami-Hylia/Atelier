using System.Buffers.Binary;
using System.Diagnostics;
using System.Drawing.Imaging;
using System.Net.Sockets;
using System.Runtime.InteropServices;

namespace Tavoletta;

/// <summary>
/// Manda all'iPad l'immagine del monitor su un collegamento separato: se rallenta o cade, la penna non se ne accorge.
/// Partono solo i riquadri cambiati, e il fotogramma successivo solo dopo la conferma del precedente: niente si accoda.
/// </summary>
sealed class ScreenLink : IDisposable
{
    const int RetryMs = 1000, KeepAliveMs = 500;

    readonly int muxPort;
    readonly Func<Rectangle> monitor;
    readonly Func<Rectangle, IScreenSource> open;
    readonly Thread thread;
    readonly ManualResetEventSlim stop = new();
    long frames;

    public ScreenLink(Func<Rectangle> monitor, int muxPort = UsbMux.DefaultPort, Func<Rectangle, IScreenSource>? open = null)
    {
        this.monitor = monitor;
        this.muxPort = muxPort;
        this.open = open ?? ScreenSource.Open;
        thread = new Thread(Run) { Name = "Schermo per iPad", IsBackground = true };
        thread.Start();
    }

    /// <summary>Fotogrammi confermati dall'iPad dall'avvio, esclusi quelli vuoti.</summary>
    public long Frames => Volatile.Read(ref frames);

    public void Dispose()
    {
        stop.Set();
        thread.Join(1000);
    }

    void Run()
    {
        while (!stop.IsSet)
        {
            try
            {
                foreach (var device in UsbMux.ListDevices(muxPort))
                {
                    using var socket = UsbMux.Connect(muxPort, device.Id, Protocol.ScreenPort);
                    if (socket != null) Serve(socket);
                }
            }
            // ExternalException: Windows non concede lo schermo, per esempio durante una richiesta di amministratore.
            catch (Exception e) when (e is SocketException or IOException or ProtocolException or ExternalException or AggregateException) { }
            stop.Wait(RetryMs);
        }
    }

    void Serve(Socket socket)
    {
        IScreenSource? source = null;
        ScreenEncoder? encoder = null;
        var bounds = Rectangle.Empty;
        long lastSent = 0;
        Span<byte> ack = stackalloc byte[1];
        try
        {
            while (!stop.IsSet)
            {
                if (monitor() is var wanted && wanted != bounds)
                {
                    source?.Dispose();
                    source = null;
                    source = open(wanted);
                    encoder = new ScreenEncoder(wanted.Size);
                    bounds = wanted;
                }
                source!.Grab();
                var frame = encoder!.Encode(source.Pixels, source.Stride, out int tiles);
                // Anche a schermo fermo parte ogni tanto un fotogramma vuoto: così un collegamento morto si scopre.
                if (tiles == 0 && Stopwatch.GetElapsedTime(lastSent).TotalMilliseconds < KeepAliveMs) continue;
                for (int sent = 0; sent < frame.Length;) sent += socket.Send(frame[sent..]);
                lastSent = Stopwatch.GetTimestamp();
                if (socket.Receive(ack) == 0) return;
                if (tiles > 0) Volatile.Write(ref frames, frames + 1);
            }
        }
        finally
        {
            source?.Dispose();
        }
    }
}

/// <summary>Trova i riquadri cambiati dal fotogramma precedente e li comprime in JPEG.</summary>
sealed unsafe class ScreenEncoder
{
    public const int Tile = 128;

    static readonly ImageCodecInfo Jpeg = ImageCodecInfo.GetImageEncoders().First(codec => codec.FormatID == ImageFormat.Jpeg.Guid);

    readonly Size size;
    readonly byte[] previous;
    readonly MemoryStream frame = new();
    bool first = true;

    public ScreenEncoder(Size size)
    {
        this.size = size;
        previous = new byte[size.Width * size.Height * 4];
    }

    /// <summary>Il risultato vale fino alla chiamata successiva.</summary>
    public ReadOnlySpan<byte> Encode(nint pixels, int stride, out int tiles)
    {
        int columns = (size.Width + Tile - 1) / Tile, rows = (size.Height + Tile - 1) / Tile;
        var changed = new bool[columns * rows];
        Parallel.For(0, changed.Length, index => changed[index] = Update(pixels, stride, Area(index, 1)) || first);
        first = false;

        // I riquadri vicini sulla stessa riga diventano una striscia sola: all'iPad ogni JPEG costa quasi 1 ms, grande o piccolo.
        var strips = new List<Rectangle>();
        for (int index = 0, length; index < changed.Length; index += length)
        {
            length = 1;
            if (!changed[index]) continue;
            while ((index + length) % columns != 0 && changed[index + length]) length++;
            strips.Add(Area(index, length));
        }
        var images = new MemoryStream[strips.Count];
        Parallel.For(0, images.Length, index => images[index] = Compress(pixels, stride, strips[index]));
        tiles = strips.Count;

        Span<byte> header = stackalloc byte[8];
        frame.SetLength(0);
        BinaryPrimitives.WriteUInt16LittleEndian(header, Protocol.ScreenVersion);
        BinaryPrimitives.WriteUInt16LittleEndian(header[2..], (ushort)size.Width);
        BinaryPrimitives.WriteUInt16LittleEndian(header[4..], (ushort)size.Height);
        BinaryPrimitives.WriteUInt16LittleEndian(header[6..], (ushort)tiles);
        frame.Write(header);
        foreach (var (area, data) in strips.Zip(images))
        {
            BinaryPrimitives.WriteUInt16LittleEndian(header, (ushort)area.X);
            BinaryPrimitives.WriteUInt16LittleEndian(header[2..], (ushort)area.Y);
            BinaryPrimitives.WriteInt32LittleEndian(header[4..], (int)data.Length);
            frame.Write(header);
            data.WriteTo(frame);
        }
        return frame.GetBuffer().AsSpan(0, (int)frame.Length);

        Rectangle Area(int index, int length) =>
            Rectangle.Intersect(new(index % columns * Tile, index / columns * Tile, length * Tile, Tile), new(Point.Empty, size));
    }

    /// <summary>Vero se il riquadro è cambiato; in quel caso lo ricorda.</summary>
    bool Update(nint pixels, int stride, Rectangle area)
    {
        bool different = false;
        for (int y = area.Top; y < area.Bottom; y++)
        {
            int start = (y * size.Width + area.X) * 4, length = area.Width * 4;
            var now = new ReadOnlySpan<byte>((byte*)pixels + (long)y * stride + area.X * 4, length);
            var before = previous.AsSpan(start, length);
            if (!different && now.SequenceEqual(before)) continue;
            different = true;
            now.CopyTo(before);
        }
        return different;
    }

    MemoryStream Compress(nint pixels, int stride, Rectangle area)
    {
        using var image = new Bitmap(area.Width, area.Height, stride, PixelFormat.Format32bppRgb,
            pixels + area.Y * stride + area.X * 4);
        using var options = new EncoderParameters(1);
        options.Param[0] = new EncoderParameter(System.Drawing.Imaging.Encoder.Quality, 90L);
        var data = new MemoryStream();
        image.Save(data, Jpeg, options);
        return data;
    }
}
