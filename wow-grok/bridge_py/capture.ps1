# Screen-captures the top-left corner of the WoW client window and decodes the
# WoWGrok pixel strip (see Codec.lua in the addon). Prints one JSON line per
# new message to stdout. Started by bridge.js; can also be run by hand.
#
# 0.1.40: the add-on (0.1.38+) paints a two-row "finder" header above the strip
# (a 16-cell white/black ruler, then red, green, blue, white). This script finds
# that header, measures the cell size from it, and reads the strip below it, the
# same way bridge_py/strip_codec.py does for the Mac app. A frame with no finder
# (add-on 0.1.37 or older) is still read from the top-left corner with magic C7 1A.
#
#   capture.ps1 -TestImage strip.png    decode a PNG once and exit (used by tests)
#   capture.ps1 -TestRaw f.bin -TestWidth W -TestHeight H
#                                       decode raw top-down BGRA bytes and exit
#                                       (tests on machines without System.Drawing)

param(
  [int]$Cell = 4,
  [int]$Cells = 200,
  [int]$MaxRows = 48,
  [int]$IntervalMs = 250,
  [string]$ProcessName = "WowB",
  [string]$TestImage = "",
  [string]$TestRaw = "",
  [int]$TestWidth = 0,
  [int]$TestHeight = 0
)

$ErrorActionPreference = "Continue"
[Console]::OutputEncoding = [Text.Encoding]::UTF8

function Emit($obj) {
  [Console]::Out.WriteLine((ConvertTo-Json -Compress -InputObject $obj))
  [Console]::Out.Flush()
}

# Decoder compiled in-process (plain C# 5 so Windows PowerShell 5.1 can build it).
# Works on a raw BGRA pixel buffer; it mirrors bridge_py/strip_codec.py.
Add-Type -TypeDefinition @"
using System;
using System.Collections.Generic;
using System.Text;

public class WgStripResult {
  public int Status;        // 0 = no strip, 1 = message, 2 = strip seen but rejected
  public int Id;
  public string Text;
  public string Error;
  public bool FinderFound;
  public int FinderX;
  public int FinderY;
  public double FinderCell;
  public string Mode;       // "finder" or "legacy"
}

public static class WgStrip {
  const int Magic1 = 0xC7;
  const int Magic2 = 0x1A;
  const int FinderRows = 2;
  const int RulerCells = 16;
  const int FinderMinCell = 3;
  static readonly int[] FinderKey = new int[] { 4, 2, 1, 7 };

  static int[] FinderRow() {
    int[] row = new int[RulerCells + FinderKey.Length];
    for (int i = 0; i < RulerCells; i++) row[i] = (i % 2 == 0) ? 7 : 0;
    for (int i = 0; i < FinderKey.Length; i++) row[RulerCells + i] = FinderKey[i];
    return row;
  }

  // Each channel is either fully on or off, so anything past mid-grey counts as on.
  static int CellAt(byte[] px, int w, int h, int stride, int x, int y) {
    int o = y * stride + x * 4;
    int v = 0;
    if (px[o + 2] >= 128) v += 4;
    if (px[o + 1] >= 128) v += 2;
    if (px[o] >= 128) v += 1;
    return v;
  }

  // Runs along row y: {value, start, length}; 1 px runs (edge noise) join the previous run.
  static List<int[]> RowRuns(byte[] px, int w, int h, int stride, int y) {
    List<int[]> raw = new List<int[]>();
    int prev = -1, start = 0, length = 0;
    for (int x = 0; x < w; x++) {
      int v = CellAt(px, w, h, stride, x, y);
      if (prev < 0) { prev = v; start = x; length = 1; }
      else if (v == prev) { length++; }
      else { raw.Add(new int[] { prev, start, length }); prev = v; start = x; length = 1; }
    }
    if (prev >= 0) raw.Add(new int[] { prev, start, length });
    List<int[]> cleaned = new List<int[]>();
    for (int i = 0; i < raw.Count; i++) {
      int[] r = raw[i];
      if (r[2] == 1 && cleaned.Count > 0) {
        cleaned[cleaned.Count - 1][2] += 1;
        continue;
      }
      cleaned.Add(new int[] { r[0], r[1], r[2] });
    }
    return cleaned;
  }

  static int MedianInt(int[] vals) {
    int[] s = (int[])vals.Clone();
    Array.Sort(s);
    int n = s.Length;
    if (n == 0) return 0;
    if (n % 2 == 1) return s[n / 2];
    return (int)Math.Round((s[n / 2 - 1] + s[n / 2]) / 2.0, MidpointRounding.ToEven);
  }

  static bool MatchFinder(List<int[]> runs, out int originX, out double cellF) {
    originX = 0; cellF = 0;
    int[] needed = FinderRow();
    int m = needed.Length;
    if (runs.Count < m) return false;
    for (int i = 0; i + m <= runs.Count; i++) {
      bool same = true;
      int[] lengths = new int[m];
      for (int k = 0; k < m; k++) {
        if (runs[i + k][0] != needed[k]) { same = false; break; }
        lengths[k] = runs[i + k][2];
      }
      if (!same) continue;
      int cell = MedianInt(lengths);
      if (cell < FinderMinCell) continue;
      int slop = Math.Max(2, (int)(0.45 * cell) + 1);
      bool ok = true;
      for (int k = 0; k < m; k++) {
        if (Math.Abs(lengths[k] - cell) > slop) { ok = false; break; }
      }
      if (!ok) continue;
      int start = runs[i][1];
      int end = runs[i + m - 1][1] + runs[i + m - 1][2];
      originX = start;
      cellF = (end - start) / (double)m;
      return true;
    }
    return false;
  }

  public static bool LocateFinder(byte[] px, int w, int h, int stride, out int fx, out int fy, out double fcell) {
    fx = 0; fy = 0; fcell = 0;
    int y0 = -1, y1 = -1, x0 = 0;
    double c0 = 0, sum = 0;
    int count = 0;
    for (int y = 0; y < h; y++) {
      int x; double c;
      if (MatchFinder(RowRuns(px, w, h, stride, y), out x, out c)) {
        if (y0 < 0) { y0 = y; x0 = x; c0 = c; y1 = y; sum = c; count = 1; }
        else if (y == y1 + 1 && Math.Abs(x - x0) <= 2 && Math.Abs(c - c0) <= 2) { y1 = y; sum += c; count++; }
        else if (y > y1 + 1) break;
      } else if (y0 >= 0 && y > y1 + 1) {
        break;
      }
    }
    if (y0 < 0) return false;
    fx = x0; fy = y0; fcell = sum / count;
    return true;
  }

  // Cell centre, majority vote over 3x3 so mild blur does not flip a cell.
  static int SamplePx(byte[] px, int w, int h, int stride, int x, int y) {
    if (x > w - 1) x = w - 1;
    if (x < 0) x = 0;
    if (y > h - 1) y = h - 1;
    if (y < 0) y = 0;
    int[] counts = new int[8];
    int total = 0;
    for (int dy = -1; dy <= 1; dy++) {
      for (int dx = -1; dx <= 1; dx++) {
        int xx = x + dx, yy = y + dy;
        if (xx >= 0 && xx < w && yy >= 0 && yy < h) {
          counts[CellAt(px, w, h, stride, xx, yy)]++;
          total++;
        }
      }
    }
    if (total == 0) return 0;
    int best = 0;
    for (int v = 1; v < 8; v++) if (counts[v] > counts[best]) best = v;
    if (counts[best] >= 5) return best;
    return CellAt(px, w, h, stride, x, y);
  }

  static void Fletcher16(int[] data, int from, int to, out int s1, out int s2) {
    s1 = 0; s2 = 0;
    for (int i = from; i <= to; i++) {
      s1 = (s1 + data[i]) % 255;
      s2 = (s2 + s1) % 255;
    }
  }

  // Shared bit unpacking. getCell(i) returns the 3-bit value of cell i, or -1 past the image.
  delegate int CellGetter(int i);

  static WgStripResult Unpack(CellGetter getCell, int total) {
    int acc = 0, nbits = 0, needed = 6;
    List<int> bytes = new List<int>();
    for (int i = 0; i < total; i++) {
      int v = getCell(i);
      if (v < 0) {
        if (bytes.Count < needed) return Err("truncated");
        break;
      }
      acc = (acc << 3) | v;
      nbits += 3;
      while (nbits >= 8) {
        bytes.Add((acc >> (nbits - 8)) & 0xFF);
        nbits -= 8;
        acc = nbits > 0 ? (acc & ((1 << nbits) - 1)) : 0;
        if (bytes.Count == 2) {
          if (bytes[0] != Magic1 || bytes[1] != Magic2) return null;
        }
        if (bytes.Count == 6) {
          int length = bytes[4] * 256 + bytes[5];
          needed = 8 + length;
          if (needed > (total * 3) / 8) return Err("length");
        }
        if (bytes.Count >= needed) break;
      }
      if (bytes.Count >= needed) break;
    }
    if (bytes.Count < needed) return Err("truncated");
    int len = bytes[4] * 256 + bytes[5];
    int[] arr = bytes.ToArray();
    int s1, s2;
    Fletcher16(arr, 2, 5 + len, out s1, out s2);
    if (arr[6 + len] != s1 || arr[7 + len] != s2) return Err("checksum");
    byte[] payload = new byte[len];
    for (int k = 0; k < len; k++) payload[k] = (byte)arr[6 + k];
    WgStripResult r = new WgStripResult();
    r.Status = 1;
    r.Id = arr[2] * 256 + arr[3];
    r.Text = Encoding.UTF8.GetString(payload);
    return r;
  }

  static WgStripResult Err(string e) {
    WgStripResult r = new WgStripResult();
    r.Status = 2;
    r.Error = e;
    return r;
  }

  static WgStripResult DecodeAt(byte[] px, int w, int h, int stride, int originX, int originY,
                                double cellPx, int cells, int maxRows, int rowOffset) {
    if (cellPx < FinderMinCell) return null;
    return Unpack(delegate(int i) {
      int c = i % cells;
      int r = i / cells;
      int x = (int)Math.Round(originX + (c + 0.5) * cellPx, MidpointRounding.ToEven);
      int y = (int)Math.Round(originY + (r + rowOffset + 0.5) * cellPx, MidpointRounding.ToEven);
      if (x >= w || y >= h) return -1;
      return SamplePx(px, w, h, stride, x, y);
    }, cells * maxRows);
  }

  // Add-on 0.1.37 and older: strip at 0,0 with no finder; cell centres on a fixed grid.
  static WgStripResult DecodeLegacy(byte[] px, int w, int h, int stride, int cell, int cells, int maxRows, int scale) {
    int side = cell * scale;
    return Unpack(delegate(int i) {
      int c = i % cells;
      int r = i / cells;
      int x = Math.Min(w - 1, Math.Max(0, c * side + side / 2));
      int y = Math.Min(h - 1, Math.Max(0, r * side + side / 2));
      return CellAt(px, w, h, stride, x, y);
    }, cells * maxRows);
  }

  // A capture can be wider than the strip (1200 px crop) without being 2x.
  static int InferScale(int imgWidth, int cells, int cell) {
    int logicalW = cells * cell;
    if (logicalW == 0) return 1;
    double ratio = imgWidth / (double)logicalW;
    int nearest = Math.Max(1, (int)Math.Round(ratio, MidpointRounding.ToEven));
    if (Math.Abs(ratio - nearest) <= 0.2) return nearest;
    return 1;
  }

  public static WgStripResult Decode(byte[] px, int w, int h, int stride, int cell, int cells, int maxRows) {
    WgStripResult last = null;
    int fx, fy; double fc;
    bool found = LocateFinder(px, w, h, stride, out fx, out fy, out fc);
    if (found) {
      double[] cellTries = new double[] { fc, fc - 0.05, fc + 0.05 };
      int[,] offs = new int[,] { { 0, 0 }, { 0, -1 }, { 0, 1 }, { -1, 0 }, { 1, 0 } };
      for (int t = 0; t < cellTries.Length; t++) {
        for (int o = 0; o < 5; o++) {
          WgStripResult m = DecodeAt(px, w, h, stride, fx + offs[o, 0], fy + offs[o, 1],
                                     cellTries[t], cells, maxRows, FinderRows);
          if (m != null && m.Status == 1) { m.Mode = "finder"; m.FinderFound = true; m.FinderX = fx; m.FinderY = fy; m.FinderCell = fc; return m; }
          if (m != null) last = m;
        }
      }
      if (last != null) {
        last.Mode = "finder"; last.FinderFound = true; last.FinderX = fx; last.FinderY = fy; last.FinderCell = fc;
        return last;
      }
    }
    WgStripResult legacy = DecodeLegacy(px, w, h, stride, cell, cells, maxRows, InferScale(w, cells, cell));
    if (legacy == null) legacy = new WgStripResult();
    legacy.Mode = "legacy";
    legacy.FinderFound = found;
    if (found) { legacy.FinderX = fx; legacy.FinderY = fy; legacy.FinderCell = fc; }
    return legacy;
  }
}
"@

function Convert-Result($res) {
  # Same shapes the old script emitted: {id,text}, {error}, or $null for "no strip".
  if ($res.Status -eq 1) { return @{ id = $res.Id; text = $res.Text } }
  if ($res.Status -eq 2) { return @{ error = $res.Error } }
  return $null
}

if ($TestRaw -ne "") {
  # Raw top-down BGRA, no System.Drawing needed (Linux / CI).
  $bytes = [IO.File]::ReadAllBytes($TestRaw)
  $res = [WgStrip]::Decode($bytes, $TestWidth, $TestHeight, $TestWidth * 4, $Cell, $Cells, $MaxRows)
  $msg = Convert-Result $res
  if ($msg) { Emit $msg } else { Emit @{ error = "no valid strip in image" } }
  exit 0
}

Add-Type -AssemblyName System.Drawing

# Bitmap -> top-down BGRA bytes (Format32bppArgb), the layout WgStrip reads.
function Get-Pixels($bmp) {
  $rect = New-Object System.Drawing.Rectangle 0, 0, $bmp.Width, $bmp.Height
  $data = $bmp.LockBits($rect, [System.Drawing.Imaging.ImageLockMode]::ReadOnly, [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
  try {
    $stride = $data.Stride
    $buf = New-Object byte[] ($stride * $bmp.Height)
    [System.Runtime.InteropServices.Marshal]::Copy($data.Scan0, $buf, 0, $buf.Length)
  } finally {
    $bmp.UnlockBits($data)
  }
  return @{ bytes = $buf; stride = $stride }
}

if ($TestImage -ne "") {
  $bmp = [System.Drawing.Bitmap]::FromFile($TestImage)
  $px = Get-Pixels $bmp
  $res = [WgStrip]::Decode($px.bytes, $bmp.Width, $bmp.Height, $px.stride, $Cell, $Cells, $MaxRows)
  $bmp.Dispose()
  $msg = Convert-Result $res
  if ($msg) { Emit $msg } else { Emit @{ error = "no valid strip in image" } }
  exit 0
}

Add-Type -TypeDefinition @"
using System;
using System.Runtime.InteropServices;
public class CapWin {
  [DllImport("user32.dll")] public static extern bool ClientToScreen(IntPtr h, ref POINT p);
  [DllImport("user32.dll")] public static extern bool GetClientRect(IntPtr h, out RECT r);
  [DllImport("user32.dll")] public static extern bool IsIconic(IntPtr h);
  [DllImport("user32.dll")] public static extern bool SetProcessDPIAware();
  [StructLayout(LayoutKind.Sequential)] public struct POINT { public int X; public int Y; }
  [StructLayout(LayoutKind.Sequential)] public struct RECT { public int Left; public int Top; public int Right; public int Bottom; }
}
"@
[void][CapWin]::SetProcessDPIAware()

$lastId = -1
$lastWarn = [DateTime]::MinValue
$proc = $null
# Capture more than the strip itself (like the Mac app): the finder, not a fixed
# 0,0 grid, says where the cells are. Clamp to the client area.
$capW = 1200
$capH = 320
while ($true) {
  if (-not $proc -or $proc.HasExited) {
    $proc = Get-Process $ProcessName -ErrorAction SilentlyContinue | Where-Object { $_.MainWindowHandle -ne 0 } | Select-Object -First 1
    if (-not $proc) {
      Emit @{ info = "waiting for $ProcessName window" }
      Start-Sleep -Seconds 3
      continue
    }
    Emit @{ info = "attached to '$($proc.MainWindowTitle)' (pid $($proc.Id))" }
  }
  $hwnd = $proc.MainWindowHandle
  if ([CapWin]::IsIconic($hwnd)) { Start-Sleep -Milliseconds 1000; continue }
  $pt = New-Object CapWin+POINT
  [void][CapWin]::ClientToScreen($hwnd, [ref]$pt)
  $rc = New-Object CapWin+RECT
  $w = $capW
  $h = $capH
  if ([CapWin]::GetClientRect($hwnd, [ref]$rc)) {
    $cw = $rc.Right - $rc.Left
    $ch = $rc.Bottom - $rc.Top
    if ($cw -gt 0 -and $cw -lt $w) { $w = $cw }
    if ($ch -gt 0 -and $ch -lt $h) { $h = $ch }
  }
  $bmp = New-Object System.Drawing.Bitmap $w, $h
  $g = [System.Drawing.Graphics]::FromImage($bmp)
  $ok = $true
  try { $g.CopyFromScreen($pt.X, $pt.Y, 0, 0, $bmp.Size) } catch { $ok = $false }
  $g.Dispose()
  if ($ok) {
    $px = Get-Pixels $bmp
    $res = [WgStrip]::Decode($px.bytes, $w, $h, $px.stride, $Cell, $Cells, $MaxRows)
    if ($res.Status -eq 2) {
      # Magic matched but the frame didn't validate: say so, at most every 5 s.
      if (([DateTime]::Now - $lastWarn).TotalSeconds -ge 5) {
        $lastWarn = [DateTime]::Now
        Emit @{ warn = "strip seen but rejected: $($res.Error)" }
      }
    } elseif ($res.Status -eq 1) {
      $key = "$($res.Id):$($res.Text)"
      if ($key -ne $lastId) {
        $lastId = $key
        Emit @{ id = $res.Id; text = $res.Text }
      }
    } else {
      if (([DateTime]::Now - $lastWarn).TotalSeconds -ge 5) {
        $lastWarn = [DateTime]::Now
        if ($res.FinderFound) {
          Emit @{ info = ("finder at {0},{1} cell_px={2:N2} but no magic; bitmap {3}x{4}" -f $res.FinderX, $res.FinderY, $res.FinderCell, $w, $h) }
        } else {
          Emit @{ info = "no finder and no legacy magic in ${w}x${h} px capture" }
        }
      }
    }
  }
  $bmp.Dispose()
  Start-Sleep -Milliseconds $IntervalMs
}
