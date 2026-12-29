// The dial from index.html as a frameless Windows desktop widget.
// Written for the C# 5 compiler that ships with Windows, so building needs no installs.
using System;
using System.Collections.Generic;
using System.Globalization;
using System.IO;
using System.Media;
using System.Reflection;
using System.Runtime.InteropServices;
using System.Runtime.Versioning;
using System.Threading;
using System.Windows;
using System.Windows.Automation.Peers;
using System.Windows.Automation.Provider;
using System.Windows.Controls;
using System.Windows.Input;
using System.Windows.Interop;
using System.Windows.Markup;
using System.Windows.Media;
using System.Windows.Media.Animation;
using System.Windows.Threading;
using Microsoft.Win32;
using Path = System.Windows.Shapes.Path;

[assembly: AssemblyTitle("Countdown Timer")]
[assembly: AssemblyVersion("1.1.0.0")]
[assembly: TargetFramework(".NETFramework,Version=v4.8")]

static class Program
{
    [STAThread]
    static void Main()
    {
        bool first;
        using (var show = new EventWaitHandle(false, EventResetMode.AutoReset, "CountdownTimerWidget", out first))
        {
            if (!first) { show.Set(); return; }     // already running: bring that one forward

            var app = new Application();
            var widget = new Widget();
            ThreadPool.RegisterWaitForSingleObject(show,
                (state, timedOut) => app.Dispatcher.BeginInvoke(new Action(() => widget.Window.Activate())), null, -1, false);
            app.Run(widget.Window);
        }
    }
}

static class Settings
{
    const string Key = @"HKEY_CURRENT_USER\Software\CountdownTimer";
    const string RunKey = @"Software\Microsoft\Windows\CurrentVersion\Run";
    const string RunName = "CountdownTimer";

    public static int? Get(string name) { return Registry.GetValue(Key, name, null) as int?; }
    public static void Set(string name, int value) { Registry.SetValue(Key, name, value, RegistryValueKind.DWord); }

    static string Command { get { return "\"" + Assembly.GetExecutingAssembly().Location + "\""; } }

    public static bool OpensAtLogin
    {
        get
        {
            using (var run = Registry.CurrentUser.OpenSubKey(RunKey))
                return run != null && run.GetValue(RunName) as string == Command;
        }
        set
        {
            using (var run = Registry.CurrentUser.CreateSubKey(RunKey))
                if (value) run.SetValue(RunName, Command); else run.DeleteValue(RunName, false);
        }
    }
}

sealed class Widget
{
    const double Margin = 16;       // room around the dial for its shadow
    const double MuteSpace = 40;    // strip under the dial for the mute button

    public readonly Window Window;
    readonly Grid timer;
    readonly Border dialCase;
    readonly Path soundOn, soundOff;
    readonly ScaleTransform bob;
    readonly RotateTransform shake;
    readonly Dial dial = new Dial();
    readonly SoundPlayer chime = new SoundPlayer(Chime.Wav());
    readonly DispatcherTimer ticker = new DispatcherTimer { Interval = TimeSpan.FromMilliseconds(200) };

    DateTime? endAt;                // wall-clock end time while running, so sleep can't cause drift
    double dialed;                  // minutes the dial shows while it isn't running
    bool dragging;
    double? dragTotal;
    double dragLast;
    bool floats = Settings.Get("floats") != 0;
    bool soundEnabled = Settings.Get("sound") != 0;
    bool shakes = Settings.Get("shake") != 0;
    double size = Settings.Get("size") ?? 260;
    IntPtr handle;

    public Widget()
    {
        using (var xaml = Assembly.GetExecutingAssembly().GetManifestResourceStream("widget.xaml"))
            Window = (Window)XamlReader.Load(xaml);
        timer = (Grid)Window.FindName("Timer");
        dialCase = (Border)Window.FindName("Case");
        bob = (ScaleTransform)Window.FindName("Bob");
        shake = (RotateTransform)Window.FindName("Shake");
        soundOn = (Path)Window.FindName("SoundOn");
        soundOff = (Path)Window.FindName("SoundOff");
        timer.Children.Add(dial);
        timer.ContextMenu = OptionsMenu();

        timer.MouseLeftButtonDown += Press;
        dial.MouseMove += (s, e) => { if (dragging) Turn(e.GetPosition(dial)); };
        dial.MouseLeftButtonUp += (s, e) => dial.ReleaseMouseCapture();
        dial.LostMouseCapture += (s, e) => EndDrag();
        dial.KeyDown += KeyPressed;
        dial.SetMinutes = SetMinutes;

        var sound = (Button)Window.FindName("Sound");
        System.Windows.Automation.AutomationProperties.SetName(sound, "Sound");
        sound.Click += (s, e) =>
        {
            soundEnabled = !soundEnabled;
            Settings.Set("sound", soundEnabled ? 1 : 0);
            ShowSound();
            if (soundEnabled) chime.Play(); else chime.Stop();      // turning sound on doubles as a preview
        };

        Window.SourceInitialized += (s, e) => PlaceWindow();
        Window.Loaded += (s, e) => dial.Focus();
        Window.Closing += (s, e) => { SavePosition(); KeepAwake(false); };
        ticker.Tick += (s, e) => Tick();

        ApplySize();
        ShowSound();
        Render();
    }

    // ---------- Timer ----------

    double MinutesLeft
    {
        get { return endAt.HasValue ? Math.Max(0, (endAt.Value - DateTime.UtcNow).TotalMinutes) : dialed; }
    }

    void Show(double minutes)       // turn the disc without starting
    {
        dialed = Math.Min(60, Math.Max(0, Math.Floor(minutes + .5)));
        endAt = null;
        Window.Title = "Countdown Timer";
        StopShaking();
        Render();
    }

    void Start()                    // at zero this simply stays stopped
    {
        endAt = dialed > 0 ? DateTime.UtcNow.AddMinutes(dialed) : (DateTime?)null;
        ticker.IsEnabled = endAt.HasValue;
        KeepAwake(endAt.HasValue);
        Render();
    }

    void SetMinutes(double minutes) { Show(minutes); Start(); }

    void Tick()
    {
        if (endAt.HasValue && MinutesLeft <= 0) Finish(); else Render();
    }

    void Finish()
    {
        dialed = 0;
        Start();
        Window.Title = "Time's up";
        if (soundEnabled) chime.Play();
        if (!SystemParameters.ClientAreaAnimation) return;
        if (shakes) { Shake(); return; }
        var pulse = new DoubleAnimation(1, 1.03, TimeSpan.FromSeconds(.25))
        {
            AutoReverse = true, RepeatBehavior = new RepeatBehavior(3), EasingFunction = new SineEase { EasingMode = EasingMode.EaseInOut }
        };
        bob.BeginAnimation(ScaleTransform.ScaleXProperty, pulse);
        bob.BeginAnimation(ScaleTransform.ScaleYProperty, pulse);
    }

    void Shake()                    // rattle like an alarm clock: 20 swings of 0.1 s
    {
        var swing = new DoubleAnimationUsingKeyFrames { RepeatBehavior = new RepeatBehavior(20) };
        foreach (var frame in new[] { Tuple.Create(0, 0), Tuple.Create(25, 5), Tuple.Create(75, -5), Tuple.Create(100, 0) })
            swing.KeyFrames.Add(new LinearDoubleKeyFrame(frame.Item2, TimeSpan.FromMilliseconds(frame.Item1)));
        shake.BeginAnimation(RotateTransform.AngleProperty, swing);
    }

    void StopShaking() { shake.BeginAnimation(RotateTransform.AngleProperty, null); }

    void Render() { dial.Minutes = MinutesLeft; }

    void ShowSound()
    {
        soundOn.Visibility = soundEnabled ? Visibility.Visible : Visibility.Hidden;
        soundOff.Visibility = soundEnabled ? Visibility.Hidden : Visibility.Visible;
    }

    // ---------- Dial: twist to set, let go to start ----------

    void Press(object sender, MouseButtonEventArgs e)
    {
        var p = e.GetPosition(dial);
        var fromCenter = new Vector(p.X - dial.ActualWidth / 2, p.Y - dial.ActualHeight / 2).Length;
        dial.Focus();
        if (fromCenter > size * .46)    // the round dial is for twisting; the case around it moves the window
        {
            Window.DragMove();
            KeepOnScreen();
            SavePosition();
            return;
        }
        dragging = dial.CaptureMouse();
        dragTotal = null;
        if (dragging) Turn(p);
    }

    void Turn(Point p)
    {
        double x = p.X - dial.ActualWidth / 2, y = dial.ActualHeight / 2 - p.Y;
        if (new Vector(x, y).Length < dial.ActualWidth * .1) return;    // too close to the center for a reliable angle
        var minutes = (Math.Atan2(x, y) / (2 * Math.PI) * 60 + 60) % 60;
        if (!dragTotal.HasValue)
        {
            // Starting just left of the top means a full hour; just right of it means zero.
            dragTotal = minutes > 59.5 ? 60 : minutes;
        }
        else
        {
            var delta = minutes - dragLast;
            if (delta > 30) delta -= 60; else if (delta < -30) delta += 60;
            dragTotal += delta;         // unclamped, so the disc stops at 0 and 60 instead of wrapping
        }
        dragLast = minutes;
        Show(dragTotal.Value);
    }

    void EndDrag()
    {
        if (!dragging) return;
        dragging = false;
        if (dragTotal.HasValue) Start();    // a tap on the knob alone changes nothing
    }

    void KeyPressed(object sender, KeyEventArgs e)
    {
        var now = Math.Ceiling(MinutesLeft);
        switch (e.Key)
        {
            case Key.Up: case Key.Right: SetMinutes(now + 1); break;
            case Key.Down: case Key.Left: SetMinutes(now - 1); break;
            case Key.PageUp: SetMinutes(now + 5); break;
            case Key.PageDown: SetMinutes(now - 5); break;
            case Key.Home: SetMinutes(0); break;
            case Key.End: SetMinutes(60); break;
            default: return;
        }
        e.Handled = true;
    }

    // ---------- Window ----------

    void ApplySize()
    {
        timer.Width = timer.Height = size;
        dialCase.CornerRadius = new CornerRadius(size * .22);
        dial.Margin = new Thickness(size * .05);
        Window.Width = size + Margin * 2;
        Window.Height = size + Margin * 2 + MuteSpace;
    }

    void PlaceWindow()
    {
        handle = new WindowInteropHelper(Window).Handle;
        HwndSource.FromHwnd(handle).AddHook(WindowMessage);
        int? x = Settings.Get("x"), y = Settings.Get("y");
        if (x.HasValue && y.HasValue)
        {
            Native.SetWindowPos(handle, IntPtr.Zero, x.Value, y.Value, 0, 0, Native.NoSize | Native.NoZOrder | Native.NoActivate);
        }
        else
        {
            var area = SystemParameters.WorkArea;
            Window.Left = area.Left + (area.Width - Window.Width) / 2;
            Window.Top = area.Top + (area.Height - Window.Height) / 2;
        }
        KeepOnScreen();
        ApplyLevel();
    }

    // Positions are physical pixels, which stay unambiguous across displays with different scaling.
    void KeepOnScreen()
    {
        Native.Rect r;
        Native.GetWindowRect(handle, out r);
        var area = System.Windows.Forms.Screen.FromHandle(handle).WorkingArea;
        var x = Math.Max(area.Left, Math.Min(r.Left, area.Right - (r.Right - r.Left)));
        var y = Math.Max(area.Top, Math.Min(r.Top, area.Bottom - (r.Bottom - r.Top)));
        Native.SetWindowPos(handle, IntPtr.Zero, x, y, 0, 0, Native.NoSize | Native.NoZOrder | Native.NoActivate);
    }

    void SavePosition()
    {
        Native.Rect r;
        if (!Native.GetWindowRect(handle, out r)) return;
        Settings.Set("x", r.Left);
        Settings.Set("y", r.Top);
    }

    void ApplyLevel()
    {
        Window.Topmost = floats;
        if (!floats) Native.SetWindowPos(handle, Native.Bottom, 0, 0, 0, 0, Native.NoSize | Native.NoMove | Native.NoActivate);
    }

    // When it isn't floating, clicking it must not lift it off the desktop.
    IntPtr WindowMessage(IntPtr hwnd, int message, IntPtr wParam, IntPtr lParam, ref bool handled)
    {
        const int WindowPosChanging = 0x46;
        if (message == WindowPosChanging && !floats)
        {
            var pos = (Native.WindowPos)Marshal.PtrToStructure(lParam, typeof(Native.WindowPos));
            pos.InsertAfter = Native.Bottom;
            pos.Flags &= ~Native.NoZOrder;
            Marshal.StructureToPtr(pos, lParam, false);
        }
        return IntPtr.Zero;
    }

    // While counting, keep the PC and its display awake so the dial shows and the chime is on time.
    static void KeepAwake(bool on)
    {
        const uint Continuous = 0x80000000, System = 1, Display = 2;
        Native.SetThreadExecutionState(on ? Continuous | System | Display : Continuous);
    }

    // ---------- Menu ----------

    ContextMenu OptionsMenu()
    {
        var menu = new ContextMenu();
        var update = new List<Action>();
        Action<string, Func<bool>, Action> add = (title, isChecked, action) =>
        {
            var item = new MenuItem { Header = title };
            item.Click += (s, e) => action();
            if (isChecked != null) update.Add(() => item.IsChecked = isChecked());
            menu.Items.Add(item);
        };

        add("Float Above Other Windows", () => floats, () =>
        {
            floats = !floats;
            Settings.Set("floats", floats ? 1 : 0);
            ApplyLevel();
        });
        add("Shake When Time's Up", () => shakes, () =>
        {
            shakes = !shakes;
            Settings.Set("shake", shakes ? 1 : 0);
            if (shakes) Shake(); else StopShaking();    // turning it on doubles as a preview
        });
        menu.Items.Add(new Separator());
        foreach (var option in new[] { Tuple.Create("Small", 180), Tuple.Create("Medium", 260), Tuple.Create("Large", 380) })
        {
            var choice = option;
            add(choice.Item1, () => size == choice.Item2, () => PickSize(choice.Item2));
        }
        menu.Items.Add(new Separator());
        add("Open at Login", () => Settings.OpensAtLogin, () => Settings.OpensAtLogin = !Settings.OpensAtLogin);
        menu.Items.Add(new Separator());
        add("Quit Countdown Timer", null, () => Window.Close());

        menu.Opened += (s, e) => update.ForEach(refresh => refresh());
        return menu;
    }

    void PickSize(int points)
    {
        Settings.Set("size", points);
        Window.Left -= (points - size) / 2;
        size = points;
        ApplySize();
        Window.UpdateLayout();
        KeepOnScreen();
        SavePosition();
    }
}

// The clock face, drawn in the same 120-unit space as the SVG in index.html.
sealed class Dial : FrameworkElement
{
    static readonly Brush Ink = Frozen(new SolidColorBrush(Color.FromRgb(0x3d, 0x3b, 0x57)));
    static readonly Brush Disc = Frozen(new SolidColorBrush(Color.FromRgb(0xff, 0x85, 0x85)));
    static readonly Brush KnobShadow = Frozen(new RadialGradientBrush(new GradientStopCollection
    {
        new GradientStop(Color.FromArgb(77, 0x3d, 0x3b, 0x57), .72),
        new GradientStop(Color.FromArgb(26, 0x3d, 0x3b, 0x57), .84),
        new GradientStop(Color.FromArgb(0, 0x3d, 0x3b, 0x57), 1),
    }));
    static readonly Drawing Ticks = Frozen(DrawTicks());

    double minutes;
    public Action<double> SetMinutes;

    public Dial() { Focusable = true; Cursor = Cursors.Hand; }

    public double Minutes
    {
        get { return minutes; }
        set { minutes = value; InvalidateVisual(); }
    }

    static T Frozen<T>(T item) where T : Freezable { item.Freeze(); return item; }

    static Drawing DrawTicks()
    {
        var thin = new Pen(Ink, .7) { StartLineCap = PenLineCap.Round, EndLineCap = PenLineCap.Round };
        var thick = new Pen(Ink, 1.5) { StartLineCap = PenLineCap.Round, EndLineCap = PenLineCap.Round };
        var font = new Typeface(new FontFamily("Arial Rounded MT Bold, Nunito, Segoe UI"),
                                FontStyles.Normal, FontWeights.SemiBold, FontStretches.Normal);
        var ticks = new DrawingGroup();
        using (var dc = ticks.Open())
        {
            for (var m = 0; m < 60; m++)
            {
                double a = m * 6 * Math.PI / 180, x = Math.Sin(a), y = -Math.Cos(a);
                var major = m % 5 == 0;
                double from = major ? 37 : 39;
                dc.DrawLine(major ? thick : thin, new Point(x * from, y * from), new Point(x * 43, y * 43));
                if (!major) continue;
                var text = new FormattedText(m.ToString(CultureInfo.InvariantCulture), CultureInfo.InvariantCulture,
                                             FlowDirection.LeftToRight, font, 9.5, Ink, 1);
                var glyphs = text.BuildGeometry(new Point());
                var box = glyphs.Bounds;
                glyphs.Transform = new TranslateTransform(x * 51 - text.Width / 2, y * 51 - (box.Top + box.Bottom) / 2);
                dc.DrawGeometry(Ink, null, glyphs);
            }
        }
        return ticks;
    }

    static Geometry Wedge(double fraction)
    {
        const double R = 38.6;      // slightly past the colored disc, so no thin rim shows around the slice
        if (fraction <= 0) return Geometry.Empty;
        if (fraction >= 1) return new EllipseGeometry(new Point(), R, R);
        var a = fraction * 2 * Math.PI;
        var wedge = new StreamGeometry();
        using (var g = wedge.Open())
        {
            g.BeginFigure(new Point(), true, true);
            g.LineTo(new Point(0, -R), false, false);
            g.ArcTo(new Point(R * Math.Sin(a), -R * Math.Cos(a)), new Size(R, R), 0, fraction > .5, SweepDirection.Clockwise, false, false);
        }
        return wedge;
    }

    protected override void OnRender(DrawingContext dc)
    {
        var width = ActualWidth;
        dc.DrawRoundedRectangle(Brushes.White, null, new Rect(0, 0, width, width), width * .19, width * .19);
        dc.PushTransform(new MatrixTransform(width / 120, 0, 0, width / 120, width / 2, width / 2));
        dc.DrawEllipse(Disc, null, new Point(), 38, 38);
        dc.DrawGeometry(Brushes.White, null, Wedge(minutes / 60));
        dc.DrawDrawing(Ticks);
        dc.DrawEllipse(KnobShadow, null, new Point(0, .6), 16, 16);
        dc.DrawEllipse(Brushes.White, null, new Point(), 12, 12);
        dc.Pop();
    }

    protected override AutomationPeer OnCreateAutomationPeer() { return new DialPeer(this); }
}

// Lets screen readers read and set the dial as a slider.
sealed class DialPeer : FrameworkElementAutomationPeer, IRangeValueProvider
{
    readonly Dial dial;
    public DialPeer(Dial dial) : base(dial) { this.dial = dial; }
    protected override string GetNameCore() { return "Minutes"; }
    protected override string GetClassNameCore() { return "Dial"; }
    protected override AutomationControlType GetAutomationControlTypeCore() { return AutomationControlType.Slider; }
    public override object GetPattern(PatternInterface pattern)
    {
        return pattern == PatternInterface.RangeValue ? this : base.GetPattern(pattern);
    }
    public double Value { get { return Math.Ceiling(dial.Minutes); } }
    public double Minimum { get { return 0; } }
    public double Maximum { get { return 60; } }
    public double SmallChange { get { return 1; } }
    public double LargeChange { get { return 5; } }
    public bool IsReadOnly { get { return false; } }
    public void SetValue(double value) { dial.SetMinutes(value); }
}

// Three soft bell notes, about 1.5 s: the same notes and envelope as chime() in index.html.
static class Chime
{
    public static Stream Wav()
    {
        const int Rate = 44100;
        var samples = new double[(int)(Rate * 1.6)];
        var notes = new[] { 523.25, 659.25, 783.99 };       // C5, E5, G5
        for (var n = 0; n < notes.Length; n++)
        {
            var start = (int)(Rate * (.03 + n * .16));
            for (var i = 0; i < Rate * 1.15; i++)
            {
                var t = i / (double)Rate;
                samples[start + i] += Envelope(t, .2) * Math.Sin(2 * Math.PI * notes[n] * t)
                                    + Envelope(t, .04) * Math.Sin(4 * Math.PI * notes[n] * t);
            }
        }

        var stream = new MemoryStream();
        var w = new BinaryWriter(stream);
        w.Write("RIFF".ToCharArray()); w.Write(36 + samples.Length * 2);
        w.Write("WAVEfmt ".ToCharArray()); w.Write(16);
        w.Write((short)1); w.Write((short)1);               // PCM, mono
        w.Write(Rate); w.Write(Rate * 2);
        w.Write((short)2); w.Write((short)16);
        w.Write("data".ToCharArray()); w.Write(samples.Length * 2);
        foreach (var sample in samples) w.Write((short)(sample * short.MaxValue));
        w.Flush();
        stream.Position = 0;
        return stream;
    }

    static double Envelope(double t, double volume)
    {
        return t < .015 ? volume * t / .015 : volume * Math.Pow(.0001 / volume, (t - .015) / 1.135);
    }
}

static class Native
{
    public const uint NoSize = 1, NoMove = 2, NoZOrder = 4, NoActivate = 0x10;
    public static readonly IntPtr Bottom = new IntPtr(1);

    [StructLayout(LayoutKind.Sequential)]
    public struct Rect { public int Left, Top, Right, Bottom; }

    [StructLayout(LayoutKind.Sequential)]
    public struct WindowPos { public IntPtr Window, InsertAfter; public int X, Y, Width, Height; public uint Flags; }

    [DllImport("user32.dll")]
    public static extern bool GetWindowRect(IntPtr window, out Rect rect);
    [DllImport("user32.dll")]
    public static extern bool SetWindowPos(IntPtr window, IntPtr after, int x, int y, int width, int height, uint flags);
    [DllImport("kernel32.dll")]
    public static extern uint SetThreadExecutionState(uint flags);
}
