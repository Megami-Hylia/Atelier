using System.Runtime.InteropServices;

namespace Tavoletta;

/// <summary>Immagine a 32 bit di un monitor, con la prima riga in alto. Il puntatore del mouse non compare.</summary>
interface IScreenSource : IDisposable
{
    nint Pixels { get; }

    /// <summary>Byte tra l'inizio di una riga e quello della successiva.</summary>
    int Stride { get; }

    /// <summary>Aspetta per poco un cambiamento dello schermo e aggiorna <see cref="Pixels"/>. ExternalException se lo schermo non è disponibile.</summary>
    void Grab();
}

static class ScreenSource
{
    public static IScreenSource Open(Rectangle bounds)
    {
        try
        {
            return new DuplicatedScreen(bounds);
        }
        catch (ExternalException)
        {
            return new CopiedScreen(bounds);    // per esempio un monitor ruotato
        }
    }
}

/// <summary>Copia dalla scheda video con Desktop Duplication: pochi millisecondi, e si sveglia appena lo schermo cambia.</summary>
sealed unsafe partial class DuplicatedScreen : IScreenSource
{
    const int WaitMs = 100, WaitTimeout = unchecked((int)0x887A0027);

    static readonly Guid Factory1 = new("770aae78-f26f-4dba-a829-253c83d1b387"),
        Output1 = new("00cddea8-939b-4b83-a340-a685226666cc"), Texture2D = new("6f15aaf2-d208-4e89-9ab4-489535d34f9c");

    nint device, context, duplication, staging;

    public nint Pixels { get; private set; }
    public int Stride { get; private set; }

    public DuplicatedScreen(Rectangle bounds)
    {
        nint factory = 0, adapter = 0, output = 0, output1 = 0;
        try
        {
            Check(CreateDXGIFactory1(Factory1, out factory));
            (adapter, output) = Find(factory, bounds);
            Check(Marshal.QueryInterface(output, Output1, out output1));
            // 0 = tipo di driver non indicato, obbligatorio quando si sceglie la scheda; 7 = versione dell'SDK.
            Check(D3D11CreateDevice(adapter, 0, 0, 0, 0, 0, 7, out device, 0, out context));
            nint opened;
            Check(((delegate* unmanaged<nint, nint, nint*, int>)Method(output1, 22))(output1, device, &opened));    // DuplicateOutput
            duplication = opened;
            // BGRA a 8 bit, un solo livello, leggibile dal processore.
            var description = stackalloc uint[] { (uint)bounds.Width, (uint)bounds.Height, 1, 1, 87, 1, 0, 3, 0, 0x20000, 0 };
            nint texture;
            Check(((delegate* unmanaged<nint, uint*, nint, nint*, int>)Method(device, 5))(device, description, 0, &texture));    // CreateTexture2D
            staging = texture;
            Map();
        }
        catch
        {
            Dispose();
            throw;
        }
        finally
        {
            foreach (nint used in new[] { output1, output, adapter, factory }) Release(used);
        }
    }

    public void Grab()
    {
        var info = stackalloc long[6];      // DXGI_OUTDUPL_FRAME_INFO: il primo campo è l'istante dell'immagine, 0 se si è mosso solo il mouse
        nint resource;
        int result = ((delegate* unmanaged<nint, uint, long*, nint*, int>)Method(duplication, 8))(duplication, WaitMs, info, &resource);    // AcquireNextFrame
        if (result == WaitTimeout) return;
        Check(result);
        try
        {
            if (info[0] == 0) return;
            Check(Marshal.QueryInterface(resource, Texture2D, out nint image));
            ((delegate* unmanaged<nint, nint, uint, void>)Method(context, 15))(context, staging, 0);           // Unmap
            ((delegate* unmanaged<nint, nint, nint, void>)Method(context, 47))(context, staging, image);       // CopyResource
            Release(image);
            Map();
        }
        finally
        {
            Release(resource);
            ((delegate* unmanaged<nint, int>)Method(duplication, 14))(duplication);     // ReleaseFrame
        }
    }

    public void Dispose()
    {
        foreach (nint used in new[] { duplication, staging, context, device }) Release(used);
        duplication = staging = context = device = 0;
    }

    void Map()
    {
        Mapped mapped;
        Check(((delegate* unmanaged<nint, nint, uint, uint, uint, Mapped*, int>)Method(context, 14))(context, staging, 0, 1, 0, &mapped));
        (Pixels, Stride) = (mapped.Data, mapped.RowPitch);
    }

    /// <summary>La scheda video e l'uscita che mostrano quel monitor.</summary>
    static (nint Adapter, nint Output) Find(nint factory, Rectangle bounds)
    {
        nint adapter, output;
        for (uint a = 0; ((delegate* unmanaged<nint, uint, nint*, int>)Method(factory, 7))(factory, a, &adapter) == 0; a++)         // EnumAdapters
        {
            for (uint o = 0; ((delegate* unmanaged<nint, uint, nint*, int>)Method(adapter, 7))(adapter, o, &output) == 0; o++)      // EnumOutputs
            {
                OutputDescription d;
                Check(((delegate* unmanaged<nint, OutputDescription*, int>)Method(output, 7))(output, &d));                         // GetDesc
                if (Rectangle.FromLTRB(d.Left, d.Top, d.Right, d.Bottom) == bounds && d.Rotation <= 1) return (adapter, output);
                Release(output);
            }
            Release(adapter);
        }
        throw new ExternalException("monitor non catturabile direttamente");
    }

    // Metodi COM chiamati per posizione nella tabella: l'ordine è fissato dalle intestazioni di Windows.
    static nint Method(nint instance, int index) => (*(nint**)instance)[index];

    static void Release(nint instance)
    {
        if (instance != 0) Marshal.Release(instance);
    }

    static void Check(int result)
    {
        if (result < 0) throw new ExternalException("cattura dello schermo non riuscita", result);
    }

    struct Mapped { public nint Data; public int RowPitch, DepthPitch; }

    struct OutputDescription { public fixed char Name[32]; public int Left, Top, Right, Bottom, Attached, Rotation; public nint Monitor; }

    [LibraryImport("dxgi")]
    private static partial int CreateDXGIFactory1(in Guid type, out nint factory);

    [LibraryImport("d3d11")]
    private static partial int D3D11CreateDevice(nint adapter, int driver, nint software, uint flags, nint levels, uint levelCount,
        uint sdkVersion, out nint device, nint level, out nint context);
}

/// <summary>Copia con GDI: più lenta (quasi 30 ms a 2560 × 1440), ma funziona con qualunque monitor.</summary>
sealed unsafe partial class CopiedScreen : IScreenSource
{
    const uint SourceCopy = 0x00CC0020;

    readonly Rectangle bounds;
    readonly nint screen, memory, bitmap, original;

    public nint Pixels { get; }
    public int Stride => bounds.Width * 4;

    public CopiedScreen(Rectangle bounds)
    {
        this.bounds = bounds;
        // Altezza negativa: prima riga in alto.
        var info = new BitmapInfo { Size = 40, Width = bounds.Width, Height = -bounds.Height, Planes = 1, BitCount = 32 };
        screen = GetDC(0);
        memory = CreateCompatibleDC(screen);
        bitmap = CreateDIBSection(memory, &info, 0, out nint pixels, 0, 0);
        Pixels = pixels;
        if (bitmap == 0)
        {
            Dispose();
            throw new ExternalException("memoria per lo schermo non disponibile");
        }
        original = SelectObject(memory, bitmap);
    }

    public void Grab()
    {
        if (DwmFlush() != 0) Thread.Sleep(16);
        if (BitBlt(memory, 0, 0, bounds.Width, bounds.Height, screen, bounds.X, bounds.Y, SourceCopy) == 0)
            throw new ExternalException("schermo non disponibile");
        GdiFlush();
    }

    public void Dispose()
    {
        if (original != 0) SelectObject(memory, original);
        if (bitmap != 0) DeleteObject(bitmap);
        DeleteDC(memory);
        ReleaseDC(0, screen);
    }

    struct BitmapInfo
    {
        public int Size, Width, Height;
        public short Planes, BitCount;
        public int Compression, ImageSize, PixelsPerMeterX, PixelsPerMeterY, ColorsUsed, ColorsImportant, Colors;
    }

    [LibraryImport("user32")] private static partial nint GetDC(nint window);
    [LibraryImport("user32")] private static partial int ReleaseDC(nint window, nint dc);
    [LibraryImport("gdi32")] private static partial nint CreateCompatibleDC(nint dc);
    [LibraryImport("gdi32")] private static partial int DeleteDC(nint dc);
    [LibraryImport("gdi32")] private static partial nint CreateDIBSection(nint dc, BitmapInfo* info, uint usage, out nint bits, nint section, uint offset);
    [LibraryImport("gdi32")] private static partial nint SelectObject(nint dc, nint value);
    [LibraryImport("gdi32")] private static partial int DeleteObject(nint value);
    [LibraryImport("gdi32")] private static partial int GdiFlush();
    [LibraryImport("gdi32")] private static partial int BitBlt(nint to, int x, int y, int width, int height, nint from, int fromX, int fromY, uint operation);
    [LibraryImport("dwmapi")] private static partial int DwmFlush();
}
