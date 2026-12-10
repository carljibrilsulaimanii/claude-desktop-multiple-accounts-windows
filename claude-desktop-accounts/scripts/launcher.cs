// Claude Desktop profile launcher (Windows).
// Opens Claude Desktop with its own data folder, then gives that window its own taskbar
// identity and icon so it is not grouped with, or drawn like, the main Claude window.
// Settings come from profile.ini next to the exe (written by New-ClaudeWindow.ps1):
//   name=Claude P
//   dataDir=C:\Users\you\Claude-Personal
//   appId=Claude.Profile.claude-p
//   icon=C:\Users\you\ClaudeProfiles\claude-p\claude-p.ico
//   claudeExe=C:\Users\you\AppData\Local\Microsoft\WindowsApps\claude-desktop.exe
// Usage:
//   launcher.exe                         open (or re-tag an already open) profile window
//   launcher.exe --tag-shortcut a.lnk    give shortcuts the same taskbar identity, so the
//                                        window groups under a pinned shortcut
using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.IO;
using System.Management;
using System.Runtime.InteropServices;
using System.Text;
using System.Threading;

static class Launcher
{
    static Dictionary<string, string> Cfg = new Dictionary<string, string>(StringComparer.OrdinalIgnoreCase);

    [STAThread]
    static int Main(string[] args)
    {
        string ini = Path.Combine(AppDomain.CurrentDomain.BaseDirectory, "profile.ini");
        foreach (var line in File.ReadAllLines(ini))
        {
            int i = line.IndexOf('=');
            if (i > 0) Cfg[line.Substring(0, i).Trim()] = line.Substring(i + 1).Trim();
        }

        if (args.Length >= 2 && args[0] == "--tag-shortcut")
        {
            for (int i = 1; i < args.Length; i++) TagShortcut(args[i]);
            return 0;
        }

        var psi = new ProcessStartInfo(Cfg["claudeExe"], "--user-data-dir=\"" + Cfg["dataDir"] + "\"");
        psi.UseShellExecute = false;
        psi.CreateNoWindow = true;
        Process.Start(psi);

        IntPtr big = LoadIcon(32), small = LoadIcon(16);
        var tagged = new HashSet<IntPtr>();
        // The window appears a few seconds after launch, and Claude can reset its icon
        // while it loads, so keep re-applying for a few minutes, then exit.
        for (int tick = 0; tick < 240; tick++)
        {
            foreach (IntPtr h in TopWindows(ProfilePids()))
            {
                SendMessage(h, WM_SETICON, (IntPtr)ICON_BIG, big);
                SendMessage(h, WM_SETICON, (IntPtr)ICON_SMALL, small);
                if (tagged.Add(h)) TagWindow(h);
            }
            Thread.Sleep(tick < 60 ? 500 : 2000);
        }
        return 0;
    }

    static IntPtr LoadIcon(int size)
    {
        return LoadImage(IntPtr.Zero, Cfg["icon"], 1 /*IMAGE_ICON*/, size, size, 0x10 /*LR_LOADFROMFILE*/);
    }

    // The profile's main Claude process is the one whose command line names its data
    // folder and is not a helper (--type=...).
    static HashSet<uint> ProfilePids()
    {
        var set = new HashSet<uint>();
        string dir = Cfg["dataDir"];
        using (var s = new ManagementObjectSearcher(
            "SELECT ProcessId, CommandLine FROM Win32_Process WHERE Name='claude.exe'"))
        {
            foreach (ManagementObject o in s.Get())
            {
                var cl = o["CommandLine"] as string;
                if (cl != null && cl.IndexOf(dir, StringComparison.OrdinalIgnoreCase) >= 0
                    && cl.IndexOf("--type=", StringComparison.OrdinalIgnoreCase) < 0)
                    set.Add((uint)o["ProcessId"]);
            }
        }
        return set;
    }

    static List<IntPtr> TopWindows(HashSet<uint> pids)
    {
        var list = new List<IntPtr>();
        EnumWindows((h, l) =>
        {
            uint pid;
            GetWindowThreadProcessId(h, out pid);
            if (pids.Contains(pid) && IsWindowVisible(h) && GetWindow(h, 4 /*GW_OWNER*/) == IntPtr.Zero)
            {
                var sb = new StringBuilder(256);
                GetWindowText(h, sb, sb.Capacity);
                if (sb.Length > 0) list.Add(h);
            }
            return true;
        }, IntPtr.Zero);
        return list;
    }

    // ---- taskbar identity (System.AppUserModel.*) -------------------------------------
    static readonly Guid FMTID_AppUserModel = new Guid("9F4C2855-9F79-4B39-A8D0-E1D42DE1D5F3");
    static PROPERTYKEY Key(uint pid) { return new PROPERTYKEY { fmtid = FMTID_AppUserModel, pid = pid }; }

    static void TagWindow(IntPtr h)
    {
        Guid iid = typeof(IPropertyStore).GUID;
        IPropertyStore ps;
        if (SHGetPropertyStoreForWindow(h, ref iid, out ps) != 0) return;
        string exe = Process.GetCurrentProcess().MainModule.FileName;
        SetString(ps, Key(2), "\"" + exe + "\"");   // RelaunchCommand
        SetString(ps, Key(4), Cfg["name"]);         // RelaunchDisplayNameResource
        SetString(ps, Key(3), Cfg["icon"] + ",0");  // RelaunchIconResource
        SetString(ps, Key(5), Cfg["appId"]);        // ID (set last)
        Marshal.ReleaseComObject(ps);
    }

    static void TagShortcut(string lnk)
    {
        var link = (IPersistFile)Activator.CreateInstance(Type.GetTypeFromCLSID(new Guid("00021401-0000-0000-C000-000000000046")));
        link.Load(lnk, 2 /*STGM_READWRITE*/);
        var ps = (IPropertyStore)link;
        SetString(ps, Key(5), Cfg["appId"]);
        ps.Commit();
        link.Save(lnk, true);
        Marshal.ReleaseComObject(link);
        Console.WriteLine("tagged " + lnk);
    }

    static void SetString(IPropertyStore ps, PROPERTYKEY k, string v)
    {
        var pv = new PROPVARIANT { vt = 31 /*VT_LPWSTR*/, p = Marshal.StringToCoTaskMemUni(v) };
        ps.SetValue(ref k, ref pv);
        PropVariantClear(ref pv);
    }

    // ---- interop ----------------------------------------------------------------------
    const uint WM_SETICON = 0x80; const int ICON_SMALL = 0, ICON_BIG = 1;
    delegate bool EnumProc(IntPtr h, IntPtr l);
    [DllImport("user32.dll")] static extern bool EnumWindows(EnumProc cb, IntPtr l);
    [DllImport("user32.dll")] static extern uint GetWindowThreadProcessId(IntPtr h, out uint pid);
    [DllImport("user32.dll")] static extern bool IsWindowVisible(IntPtr h);
    [DllImport("user32.dll")] static extern IntPtr GetWindow(IntPtr h, uint cmd);
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern int GetWindowText(IntPtr h, StringBuilder s, int n);
    [DllImport("user32.dll")] static extern IntPtr SendMessage(IntPtr h, uint m, IntPtr w, IntPtr l);
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern IntPtr LoadImage(IntPtr inst, string name, uint type, int cx, int cy, uint flags);
    [DllImport("shell32.dll")] static extern int SHGetPropertyStoreForWindow(IntPtr h, ref Guid iid, out IPropertyStore ps);
    [DllImport("ole32.dll")] static extern int PropVariantClear(ref PROPVARIANT pv);

    [StructLayout(LayoutKind.Sequential, Pack = 4)]
    struct PROPERTYKEY { public Guid fmtid; public uint pid; }

    [StructLayout(LayoutKind.Explicit, Size = 24)]
    struct PROPVARIANT { [FieldOffset(0)] public ushort vt; [FieldOffset(8)] public IntPtr p; }

    [ComImport, Guid("886D8EEB-8CF2-4446-8D02-CDBA1DBDCF99"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    interface IPropertyStore
    {
        int GetCount(out uint c);
        int GetAt(uint i, out PROPERTYKEY k);
        int GetValue(ref PROPERTYKEY k, out PROPVARIANT v);
        int SetValue(ref PROPERTYKEY k, ref PROPVARIANT v);
        int Commit();
    }

    [ComImport, Guid("0000010b-0000-0000-C000-000000000046"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    interface IPersistFile
    {
        void GetClassID(out Guid c);
        [PreserveSig] int IsDirty();
        void Load([MarshalAs(UnmanagedType.LPWStr)] string f, uint mode);
        void Save([MarshalAs(UnmanagedType.LPWStr)] string f, bool remember);
        void SaveCompleted([MarshalAs(UnmanagedType.LPWStr)] string f);
        void GetCurFile([MarshalAs(UnmanagedType.LPWStr)] out string f);
    }
}
