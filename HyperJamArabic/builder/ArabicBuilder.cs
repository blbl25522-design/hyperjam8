// HyperJamArabic builder: makes HyperJam-WindowsNoEditor_AR_P.pak from the player's own copy of Hyper Jam.
// It reads the English localization and heading textures from the game's pak, replaces the text with
// the Arabic translation (data\ar.tsv) and the heading pictures with Arabic ones (data\heads\*.png),
// adds an Arabic font and writes a small patch pak next to the game's pak. No game files are shipped.
// C# 5 (compiled by PowerShell's Add-Type on any Windows with .NET Framework 4).
using System;
using System.Collections.Generic;
using System.Drawing;
using System.Drawing.Imaging;
using System.IO;
using System.Runtime.InteropServices;
using System.Security.Cryptography;
using System.Text;

public static class HJArabic
{
    const string GameLocres = "HyperJam/Content/Localization/Game/en/Game.locres";
    const string EngineLocres = "Engine/Content/Localization/Engine/en/Engine.locres";
    static readonly string[,] Heads = {
        { "HyperJam/Content/Maps/MainMenu/CharacterSelection/Textures/ChoosePlayers/ChoosePlayers-EN", "ChoosePlayers-EN" },
        { "HyperJam/Content/Maps/MainMenu/ArenaSelection/ChooseArena/ChooseArena-EN", "ChooseArena-EN" },
        { "HyperJam/Content/UI/TeamSelect/Textures/ChooseTeams/ChooseTeams-EN", "ChooseTeams-EN" },
        { "HyperJam/Content/Maps/MainMenu/Menus/OnlineHeading/Online-EN", "Online-EN" },
        { "HyperJam/Content/Maps/MainMenu/Menus/SessionSearch/LocalWireless-EN", "LocalWireless-EN" },
        { "HyperJam/Content/Maps/MainMenu/Menus/SessionSearch/PrivateOnline-EN", "PrivateOnline-EN" },
        { "HyperJam/Content/UI/Announcements/FightAnnouncement/FightTexture-EN-FR", "FightTexture-EN-FR" },
    };

    public static Action<string> Log = Console.WriteLine;

    // ---------------- pak reading (UE 4.22, pak version 8, unencrypted index) ----------------
    class PakEntry { public long Offset, Size, USize; public int Comp; }

    static Dictionary<string, PakEntry> ReadPakIndex(FileStream fs)
    {
        const int FooterSize = 16 + 1 + 4 + 4 + 8 + 8 + 20 + 32 * 4;
        var foot = new byte[FooterSize];
        fs.Seek(-FooterSize, SeekOrigin.End);
        ReadFull(fs, foot);
        if (BitConverter.ToUInt32(foot, 17) != 0x5A6F12E1) throw new Exception("not a UE4 pak (magic)");
        if (foot[16] != 0) throw new Exception("encrypted pak index is not supported");
        long ioff = BitConverter.ToInt64(foot, 25), isz = BitConverter.ToInt64(foot, 33);
        var ix = new byte[isz];
        fs.Seek(ioff, SeekOrigin.Begin);
        ReadFull(fs, ix);
        int p = 0;
        string mount = ReadFString(ix, ref p);
        int n = BitConverter.ToInt32(ix, p); p += 4;
        var d = new Dictionary<string, PakEntry>(StringComparer.OrdinalIgnoreCase);
        for (int i = 0; i < n; i++)
        {
            string name = ReadFString(ix, ref p);
            var e = new PakEntry();
            e.Offset = BitConverter.ToInt64(ix, p); e.Size = BitConverter.ToInt64(ix, p + 8);
            e.USize = BitConverter.ToInt64(ix, p + 16); e.Comp = ix[p + 24]; p += 25 + 20;
            if (e.Comp != 0) { int blocks = BitConverter.ToInt32(ix, p); p += 4 + blocks * 16; }
            p += 1 + 4; // encrypted flag, compression block size
            d[name] = e;
        }
        return d;
    }

    static string ReadFString(byte[] b, ref int p)
    {
        int n = BitConverter.ToInt32(b, p); p += 4;
        string s;
        if (n < 0) { s = Encoding.Unicode.GetString(b, p, -2 * n); p += -2 * n; }
        else { s = Encoding.GetEncoding(28591).GetString(b, p, n); p += n; }
        return s.TrimEnd('\0');
    }

    static void ReadFull(Stream s, byte[] b)
    {
        int o = 0;
        while (o < b.Length) { int r = s.Read(b, o, b.Length - o); if (r <= 0) throw new EndOfStreamException(); o += r; }
    }

    static byte[] Extract(FileStream fs, Dictionary<string, PakEntry> ix, string name)
    {
        PakEntry e;
        if (!ix.TryGetValue(name, out e)) throw new Exception("missing in game pak: " + name);
        if (e.Comp != 0) throw new Exception("compressed entry not supported: " + name);
        var b = new byte[e.Size];
        fs.Seek(e.Offset + 50, SeekOrigin.Begin); // skip the 50-byte per-file entry header
        ReadFull(fs, b);
        return b;
    }

    // ---------------- locres (versions 2/3: hashed keys, string table) ----------------
    class LocEntry { public string Ns, Key, Text; public uint NsHash, KeyHash, SrcHash; }

    static readonly byte[] LocMagic = {
        0x0E, 0x14, 0x74, 0x75, 0x67, 0x4A, 0x03, 0xFC, 0x4A, 0x15, 0x90, 0x9D, 0xC3, 0x37, 0x7F, 0x1B };

    static List<LocEntry> ReadLocres(byte[] b, out int ver)
    {
        for (int i = 0; i < 16; i++) if (b[i] != LocMagic[i]) throw new Exception("unexpected locres format");
        ver = b[16];
        if (ver < 2) throw new Exception("locres version " + ver + " not supported");
        int p = 17;
        long soff = BitConverter.ToInt64(b, p); p += 8;
        int q = (int)soff;
        int ns = BitConverter.ToInt32(b, q); q += 4;
        var strings = new string[ns];
        for (int i = 0; i < ns; i++) { strings[i] = ReadFString(b, ref q); q += 4; }
        p += 4; // entry count
        uint nns = BitConverter.ToUInt32(b, p); p += 4;
        var list = new List<LocEntry>();
        for (uint i = 0; i < nns; i++)
        {
            uint nh = BitConverter.ToUInt32(b, p); p += 4;
            string nsName = ReadFString(b, ref p);
            uint nk = BitConverter.ToUInt32(b, p); p += 4;
            for (uint k = 0; k < nk; k++)
            {
                var e = new LocEntry();
                e.Ns = nsName; e.NsHash = nh;
                e.KeyHash = BitConverter.ToUInt32(b, p); p += 4;
                e.Key = ReadFString(b, ref p);
                e.SrcHash = BitConverter.ToUInt32(b, p); p += 4;
                e.Text = strings[BitConverter.ToInt32(b, p)]; p += 4;
                list.Add(e);
            }
        }
        return list;
    }

    static void WriteFString(BinaryWriter w, string s)
    {
        bool ascii = true;
        foreach (char c in s) if (c >= 128) { ascii = false; break; }
        if (ascii)
        {
            byte[] e = Encoding.GetEncoding(28591).GetBytes(s + "\0");
            w.Write(e.Length); w.Write(e);
        }
        else
        {
            byte[] e = Encoding.Unicode.GetBytes(s + "\0");
            w.Write(-(e.Length / 2)); w.Write(e);
        }
    }

    static byte[] WriteLocres(int ver, List<LocEntry> entries)
    {
        var order = new List<string>();
        var groups = new Dictionary<string, List<LocEntry>>();
        foreach (var e in entries)
        {
            List<LocEntry> g;
            if (!groups.TryGetValue(e.Ns, out g)) { g = new List<LocEntry>(); groups[e.Ns] = g; order.Add(e.Ns); }
            g.Add(e);
        }
        var strings = new List<string>(); var counts = new List<int>(); var sidx = new Dictionary<string, int>();
        var body = new MemoryStream(); var w = new BinaryWriter(body);
        w.Write((uint)entries.Count);
        w.Write((uint)order.Count);
        foreach (string ns in order)
        {
            var g = groups[ns];
            w.Write(g[0].NsHash); WriteFString(w, ns); w.Write((uint)g.Count);
            foreach (var e in g)
            {
                int si;
                if (!sidx.TryGetValue(e.Text, out si)) { si = strings.Count; sidx[e.Text] = si; strings.Add(e.Text); counts.Add(0); }
                counts[si]++;
                w.Write(e.KeyHash); WriteFString(w, e.Key); w.Write(e.SrcHash); w.Write(si);
            }
        }
        w.Flush();
        var outMs = new MemoryStream(); var o = new BinaryWriter(outMs);
        o.Write(LocMagic); o.Write((byte)ver);
        o.Write((long)(17 + 8 + body.Length));
        o.Write(body.ToArray());
        o.Write(strings.Count);
        for (int i = 0; i < strings.Count; i++) { WriteFString(o, strings[i]); o.Write(counts[i]); }
        o.Flush();
        return outMs.ToArray();
    }

    // ---------------- textures: replace the BGRA8 pixels of the single inline mip ----------------
    static byte[] PatchTexture(byte[] uexp, string png)
    {
        byte[] tag = Encoding.ASCII.GetBytes("PF_B8G8R8A8");
        int i = IndexOf(uexp, tag);
        if (i < 16) throw new Exception("texture format not recognised");
        int sx = BitConverter.ToInt32(uexp, i - 16), sy = BitConverter.ToInt32(uexp, i - 12);
        int d = i + 12 + 8 + 24;
        using (var bmp = new Bitmap(png))
        {
            if (bmp.Width != sx || bmp.Height != sy)
                throw new Exception(Path.GetFileName(png) + " is " + bmp.Width + "x" + bmp.Height + ", game texture is " + sx + "x" + sy);
            var data = bmp.LockBits(new Rectangle(0, 0, sx, sy), ImageLockMode.ReadOnly, PixelFormat.Format32bppArgb);
            try
            {
                if (d + sx * sy * 4 > uexp.Length) throw new Exception("texture data out of range");
                for (int y = 0; y < sy; y++)
                    Marshal.Copy(new IntPtr(data.Scan0.ToInt64() + (long)y * data.Stride), uexp, d + y * sx * 4, sx * 4);
            }
            finally { bmp.UnlockBits(data); }
        }
        return uexp;
    }

    static int IndexOf(byte[] b, byte[] pat)
    {
        for (int i = 0; i + pat.Length <= b.Length; i++)
        {
            int k = 0;
            while (k < pat.Length && b[i + k] == pat[k]) k++;
            if (k == pat.Length) return i;
        }
        return -1;
    }

    // ---------------- pak writing (uncompressed, unencrypted, version 8) ----------------
    static byte[] EntryHeader(long off, byte[] data, SHA1 sha)
    {
        var ms = new MemoryStream(); var w = new BinaryWriter(ms);
        w.Write(off); w.Write((long)data.Length); w.Write((long)data.Length); w.Write((byte)0);
        w.Write(sha.ComputeHash(data)); w.Write((byte)0); w.Write(0u);
        w.Flush();
        return ms.ToArray();
    }

    static void WritePak(string path, SortedDictionary<string, byte[]> files)
    {
        using (var sha = SHA1.Create())
        using (var fs = new FileStream(path, FileMode.Create, FileAccess.Write))
        {
            var w = new BinaryWriter(fs);
            var ix = new MemoryStream(); var iw = new BinaryWriter(ix);
            WriteFString(iw, "../../../"); iw.Write(files.Count);
            foreach (var kv in files)
            {
                long off = fs.Position;
                w.Write(EntryHeader(0, kv.Value, sha)); w.Write(kv.Value);
                WriteFString(iw, kv.Key); iw.Write(EntryHeader(off, kv.Value, sha));
            }
            iw.Flush();
            byte[] index = ix.ToArray();
            long ioff = fs.Position;
            w.Write(index);
            w.Write(new byte[16]); w.Write((byte)0); w.Write(0x5A6F12E1u); w.Write(8);
            w.Write(ioff); w.Write((long)index.Length); w.Write(sha.ComputeHash(index)); w.Write(new byte[128]);
            w.Flush();
        }
    }

    // ---------------- build ----------------
    static Dictionary<string, string> ReadTranslations(string tsv)
    {
        var d = new Dictionary<string, string>();
        foreach (string line in File.ReadAllLines(tsv, Encoding.UTF8))
        {
            if (line.Length == 0 || line[0] == '#') continue;
            string[] c = line.Split('\t');
            if (c.Length < 3 || c[2].Length == 0) continue;
            d[c[0] + "\u0000" + c[1]] = c[2].Replace("\\n", "\n").Replace("\\r", "\r").Replace("\\t", "\t");
        }
        return d;
    }

    // Order-sensitive string comparison matching Python's sort of the relative paths.
    sealed class Ordinal : IComparer<string> { public int Compare(string a, string b) { return string.CompareOrdinal(a, b); } }

    public static int Build(string gamePak, string dataDir, string outPak, string fontName)
    {
        var files = new SortedDictionary<string, byte[]>(new Ordinal());
        using (var fs = new FileStream(gamePak, FileMode.Open, FileAccess.Read, FileShare.ReadWrite))
        {
            Log("Reading game pak index...");
            var ix = ReadPakIndex(fs);

            int ver;
            var game = ReadLocres(Extract(fs, ix, GameLocres), out ver);
            var tr = ReadTranslations(Path.Combine(dataDir, "ar.tsv"));
            int done = 0;
            foreach (var e in game)
            {
                string t;
                if (tr.TryGetValue(e.Ns + "\u0000" + e.Key, out t) && t != e.Text) { e.Text = t; done++; }
            }
            Log("Translated " + done + " of " + game.Count + " texts");
            if (done < game.Count / 2) throw new Exception("too few texts matched - different game version?");
            files[GameLocres] = WriteLocres(ver, game);

            int ever;
            var eng = ReadLocres(Extract(fs, ix, EngineLocres), out ever);
            bool fontSet = false;
            foreach (var e in eng)
                if (e.Ns == "Slate" && e.Key == "LegacyFallbackFont") { e.Text = fontName; fontSet = true; }
            if (!fontSet) throw new Exception("fallback font entry not found in Engine.locres");
            files[EngineLocres] = WriteLocres(ever, eng);

            for (int i = 0; i < Heads.GetLength(0); i++)
            {
                string asset = Heads[i, 0], png = Path.Combine(dataDir, "heads\\ar_" + Heads[i, 1] + ".png");
                files[asset + ".uexp"] = PatchTexture(Extract(fs, ix, asset + ".uexp"), png);
                files[asset + ".uasset"] = Extract(fs, ix, asset + ".uasset");
            }
            Log("Patched " + Heads.GetLength(0) + " heading pictures");
        }
        foreach (string f in Directory.GetFiles(Path.Combine(dataDir, "fonts"), "*.ttf"))
            files["Engine/Content/Slate/Fonts/" + Path.GetFileName(f)] = File.ReadAllBytes(f);
        string tmp = outPak + ".tmp";
        WritePak(tmp, files);
        if (File.Exists(outPak)) File.Delete(outPak);
        File.Move(tmp, outPak);
        Log("Wrote " + outPak + " (" + files.Count + " files)");
        return files.Count;
    }
}
