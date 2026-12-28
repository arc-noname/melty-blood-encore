// DualSense haptics: the actuators are channels 3 and 4 of the pad's USB audio device. Commands are lines on stdin:
//   p pad left right f0 f1 length attack noise - pulse; w pad left right file.wav - sound texture;
//   h pad strength frequency - steady hum (0 stops); s - silence
//
using System;
using System.Collections.Generic;
using System.Globalization;
using System.IO;
using System.Runtime.InteropServices;
using System.Text;
using System.Threading;

[ComImport, Guid("BCDE0395-E52F-467C-8E3D-C4579291692E")] class MMDeviceEnumerator { }

[ComImport, Guid("A95664D2-9614-4F35-A746-DE8DB63617E6"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
interface IMMDeviceEnumerator { [PreserveSig] int EnumAudioEndpoints(int flow, int state, out IMMDeviceCollection list); }

[ComImport, Guid("0BD7A1BE-7A1A-44DB-8397-CC5392387B5E"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
interface IMMDeviceCollection { [PreserveSig] int GetCount(out int n); [PreserveSig] int Item(int i, out IMMDevice d); }

[ComImport, Guid("D666063F-1587-4E43-81F1-B948E807363F"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
interface IMMDevice {
	[PreserveSig] int Activate(ref Guid iid, int ctx, IntPtr p, [MarshalAs(UnmanagedType.IUnknown)] out object o);
	[PreserveSig] int OpenPropertyStore(int access, out IPropertyStore s);
	[PreserveSig] int GetId([MarshalAs(UnmanagedType.LPWStr)] out string id);
}

[StructLayout(LayoutKind.Sequential)] struct PropKey { public Guid fmt; public int pid; }
[StructLayout(LayoutKind.Sequential)] struct PropVariant { public short vt, a, b, c; public IntPtr p, q; }

[ComImport, Guid("886D8EEB-8CF2-4446-8D02-CDBA1DBDCF99"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
interface IPropertyStore { [PreserveSig] int GetCount(out int n); [PreserveSig] int GetAt(int i, out PropKey k); [PreserveSig] int GetValue(ref PropKey k, out PropVariant v); }

[ComImport, Guid("1CB9AD4C-DBFA-4C32-B178-C2F568A703B2"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
interface IAudioClient {
	[PreserveSig] int Initialize(int share, int flags, long dur, long period, IntPtr fmt, IntPtr session);
	[PreserveSig] int GetBufferSize(out int n);
	[PreserveSig] int GetStreamLatency(out long l);
	[PreserveSig] int GetCurrentPadding(out int n);
	[PreserveSig] int IsFormatSupported(int share, IntPtr fmt, out IntPtr closest);
	[PreserveSig] int GetMixFormat(out IntPtr fmt);
	[PreserveSig] int GetDevicePeriod(out long def, out long min);
	[PreserveSig] int Start();
	[PreserveSig] int Stop();
	[PreserveSig] int Reset();
	[PreserveSig] int SetEventHandle(IntPtr h);
	[PreserveSig] int GetService(ref Guid iid, [MarshalAs(UnmanagedType.IUnknown)] out object o);
}

[ComImport, Guid("F294ACFC-3146-4483-A7BF-ADDCA7C260E2"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
interface IAudioRenderClient { [PreserveSig] int GetBuffer(int n, out IntPtr p); [PreserveSig] int ReleaseBuffer(int n, int flags); }

abstract class Voice { public float l, r; public abstract bool Next(out float v); }

class Pulse : Voice {
	public float f0, f1, noise; public int len, attack; int i; double ph; float lp; uint seed = 1234567;
	public override bool Next(out float v) {
		v = 0;
		if (i >= len) return false;
		float k = (float)i / len;
		float env = i < attack ? (float)i / attack : 1f - (float)(i - attack) / Math.Max(len - attack, 1);
		env = i < attack ? env : env * env * (3 - 2 * env);
		ph += 2 * Math.PI * (f0 + (f1 - f0) * k) / 48000.0;
		seed = seed * 1664525 + 1013904223;
		float n = (int)seed / 2147483648f;
		lp += (n - lp) * 0.035f;
		v = env * ((1 - noise) * (float)Math.Sin(ph) + noise * lp * 5f);
		i++;
		return true;
	}
}

class Clip : Voice {
	public float[] d; int i;
	public override bool Next(out float v) { v = i < d.Length ? d[i] : 0; return i++ < d.Length; }
}

class Pad {
	public string id; public volatile bool alive = true;
	public readonly List<Voice> voices = new List<Voice>();
	public float hum, humF = 60; float humNow; double humPh;
	readonly IMMDevice dev;
	readonly ManualResetEvent ready = new ManualResetEvent(false);
	bool ok;
	public Pad(IMMDevice d, string i) { dev = d; id = i; }

	public bool Start() {
		var t = new Thread(Run); t.IsBackground = true; t.Priority = ThreadPriority.Highest; t.SetApartmentState(ApartmentState.MTA);
		t.Start(); ready.WaitOne(3000);
		return ok;
	}

	void Run() {
		try { Loop(); } catch (Exception) { }
		alive = false; ready.Set();
	}

	void Loop() {
		object o; Guid g = typeof(IAudioClient).GUID;
		if (dev.Activate(ref g, 23, IntPtr.Zero, out o) != 0) return;
		var ac = (IAudioClient)o;
		IntPtr fmt; if (ac.GetMixFormat(out fmt) != 0) return;
		int ch = Marshal.ReadInt16(fmt, 2), rate = Marshal.ReadInt32(fmt, 4), bits = Marshal.ReadInt16(fmt, 14);
		if (ch < 4 || rate != 48000 || bits != 32) return;
		if (ac.Initialize(0, 0x40000, 200000, 0, fmt, IntPtr.Zero) != 0) return;
		var ev = new AutoResetEvent(false);
		ac.SetEventHandle(ev.SafeWaitHandle.DangerousGetHandle());
		int size; ac.GetBufferSize(out size);
		g = typeof(IAudioRenderClient).GUID; if (ac.GetService(ref g, out o) != 0) return;
		var rc = (IAudioRenderClient)o;
		var buf = new float[size * ch];
		if (ac.Start() != 0) return;
		ok = true; ready.Set();
		while (alive) {
			if (!ev.WaitOne(1000)) return;
			int pad; if (ac.GetCurrentPadding(out pad) != 0) return;
			int n = Math.Min(size - pad, size); if (n <= 0) continue;
			Array.Clear(buf, 0, n * ch);
			lock (voices) {
				for (int s = 0; s < n; s++) {
					float l = 0, r = 0, v;
					for (int k = voices.Count - 1; k >= 0; k--) {
						if (voices[k].Next(out v)) { l += v * voices[k].l; r += v * voices[k].r; } else voices.RemoveAt(k);
					}
					humNow += (hum - humNow) * 0.0004f;
					if (humNow > 0.001f) { humPh += 2 * Math.PI * humF / 48000.0; v = humNow * (float)Math.Sin(humPh); l += v; r += v; }
					buf[s * ch + 2] = Soft(l); buf[s * ch + 3] = Soft(r);
				}
			}
			IntPtr p; if (rc.GetBuffer(n, out p) != 0) return;
			Marshal.Copy(buf, 0, p, n * ch);
			rc.ReleaseBuffer(n, 0);
		}
		ac.Stop();
	}
	static float Soft(float x) { return (float)Math.Tanh(x); }
}

static class Program {
	static readonly List<Pad> pads = new List<Pad>();
	static readonly Dictionary<string, float[]> clips = new Dictionary<string, float[]>();
	static int told = -1;

	[MTAThread] static void Main() {
		Thread.CurrentThread.CurrentCulture = CultureInfo.InvariantCulture;
		var scan = new Thread(Scan); scan.IsBackground = true; scan.SetApartmentState(ApartmentState.MTA); scan.Start();
		var inp = new StreamReader(Console.OpenStandardInput(), new UTF8Encoding(false));
		string s;
		while ((s = inp.ReadLine()) != null) { try { Do(s.Trim()); } catch (Exception) { } }
		Environment.Exit(0);
	}

	static float F(string s) { return float.Parse(s, CultureInfo.InvariantCulture); }

	static void Do(string s) {
		if (s == "") return;
		if (s == "s") { lock (pads) foreach (var q in pads) lock (q.voices) { q.voices.Clear(); q.hum = 0; } return; }
		var a = s.Split(new[] { ' ' }, s[0] == 'w' ? 5 : 16);
		Pad p; lock (pads) { int i = int.Parse(a[1]); if (i < 0 || i >= pads.Count) return; p = pads[i]; }
		if (a[0] == "p") {
			var v = new Pulse { l = F(a[2]), r = F(a[3]), f0 = F(a[4]), f1 = F(a[5]), len = (int)(F(a[6]) * 48000), attack = Math.Max((int)(F(a[7]) * 48000), 48), noise = F(a[8]) };
			Add(p, v);
		} else if (a[0] == "w") {
			var d = Load(a[4]);
			if (d != null) Add(p, new Clip { l = F(a[2]), r = F(a[3]), d = d });
		} else if (a[0] == "h") { p.humF = F(a[3]); p.hum = F(a[2]); }
	}

	static void Add(Pad p, Voice v) { lock (p.voices) { if (p.voices.Count > 24) p.voices.RemoveAt(0); p.voices.Add(v); } }

	static float[] Load(string path) {
		float[] res;
		if (clips.TryGetValue(path, out res)) return res;
		clips[path] = null;
		var b = File.ReadAllBytes(path);
		int ch = 1, rate = 44100, bits = 16, at = -1, len = 0;
		for (int i = 12; i + 8 <= b.Length;) {
			string id = Encoding.ASCII.GetString(b, i, 4); int n = BitConverter.ToInt32(b, i + 4);
			if (n < 0) break;
			if (id == "fmt ") { if (BitConverter.ToInt16(b, i + 8) != 1) return null; ch = BitConverter.ToInt16(b, i + 10); rate = BitConverter.ToInt32(b, i + 12); bits = BitConverter.ToInt16(b, i + 22); }
			if (id == "data") { at = i + 8; len = Math.Min(n, b.Length - at); break; }
			i += 8 + n + (n & 1);
		}
		if (at < 0 || (bits != 16 && bits != 8)) return null;
		int step = ch * bits / 8, frames = len / step;
		int outN = (int)Math.Min((long)frames * 48000 / rate, 48000 * 7 / 10);
		res = new float[outN];
		float env = 0, lp1 = 0, lp2 = 0, peak = 0, loud = 0;
		for (int i = 0; i < outN; i++) {
			int q = at + (int)((long)i * rate / 48000) * step;
			float x = bits == 16 ? BitConverter.ToInt16(b, q) / 32768f : (b[q] - 128) / 128f;
			float m = Math.Abs(x);
			env += (m - env) * (m > env ? 0.02f : 0.0012f);
			lp1 += (x - lp1) * 0.026f; lp2 += (lp1 - lp2) * 0.026f;
			res[i] = env * (float)Math.Sin(2 * Math.PI * 90 * i / 48000.0) + lp2 * 1.5f;
			peak = Math.Max(peak, Math.Abs(res[i])); loud = Math.Max(loud, env);
		}
		if (peak < 1e-4f) return null;
		peak /= Math.Min(loud * 2, 1);
		int fade = Math.Min(960, outN);
		for (int i = 0; i < outN; i++) { res[i] /= peak; if (i > outN - fade) res[i] *= (outN - i) / (float)fade; }
		clips[path] = res;
		return res;
	}

	static void Scan() {
		for (;;) {
			try { Find(); } catch (Exception) { }
			Thread.Sleep(1500);
		}
	}

	static void Find() {
		var en = (IMMDeviceEnumerator)new MMDeviceEnumerator();
		IMMDeviceCollection list; if (en.EnumAudioEndpoints(0, 1, out list) != 0) return;
		int n; list.GetCount(out n);
		lock (pads) pads.RemoveAll(q => !q.alive);
		for (int i = 0; i < n; i++) {
			IMMDevice d; if (list.Item(i, out d) != 0) continue;
			string id; d.GetId(out id);
			lock (pads) if (pads.Exists(q => q.id == id)) continue;
			IPropertyStore ps; if (d.OpenPropertyStore(0, out ps) != 0) continue;
			var key = new PropKey { fmt = new Guid("A45C254E-DF1C-4EFD-8020-67D146A850E0"), pid = 14 };   // FriendlyName
			PropVariant v; if (ps.GetValue(ref key, out v) != 0 || v.vt != 31) continue;
			string name = Marshal.PtrToStringUni(v.p); Marshal.FreeCoTaskMem(v.p);
			if (name.IndexOf("DualSense", StringComparison.OrdinalIgnoreCase) < 0 && name.IndexOf("(Wireless Controller)") < 0) continue;
			var p = new Pad(d, id);
			if (p.Start()) lock (pads) pads.Add(p); else p.alive = false;
		}
		lock (pads) n = pads.Count;
		if (n != told) { told = n; Console.Out.Write("n " + n + "\n"); Console.Out.Flush(); }
	}
}
