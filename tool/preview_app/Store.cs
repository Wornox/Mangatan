using System;
using System.Collections.Generic;
using System.ComponentModel;
using System.Diagnostics;
using System.Globalization;
using System.IO;
using System.IO.Compression;
using System.Linq;
using System.Net.Http;
using System.Security.Cryptography;
using System.Text.RegularExpressions;
using System.Threading;
using System.Threading.Tasks;
using System.Web.Script.Serialization;

namespace MangatanBuilds
{
    /// <summary>One entry of builds.json, which tool/preview/publish.py writes.</summary>
    public sealed class Build
    {
        public long run { get; set; }
        public int build { get; set; }
        public int pr { get; set; }
        public string title { get; set; }
        public string date { get; set; }
        public string test { get; set; }
        public string changes { get; set; }
        public Download windows { get; set; }

        /// <summary>Keeps its data apart from any installed app's library.</summary>
        public bool ownProfile { get; set; }

        // For the list on the left; set by the window.
        public string Mark { get; set; }
        public bool HasMark => !string.IsNullOrEmpty(Mark);
        public bool Merged => pr == 0;
        public string Name => "Build " + build;
        public string Source => Merged ? "Everything merged so far" : "Pull request " + pr;

        public string When =>
            DateTime.TryParse(date, CultureInfo.InvariantCulture,
                DateTimeStyles.AdjustToUniversal | DateTimeStyles.AssumeUniversal, out var utc)
                ? utc.ToLocalTime().ToString("d MMM, HH:mm", CultureInfo.InvariantCulture)
                : "";

        public string Label => Name + ", " + title; // For screen readers.
        public override string ToString() => Label;
    }

    public sealed class Download
    {
        public string url { get; set; }
        public long size { get; set; }
        public string sha256 { get; set; }
    }

    public sealed class BuildList
    {
        public List<Build> builds { get; set; }
    }

    /// <summary>The list of builds and the ones kept on this PC.</summary>
    public sealed class Store
    {
        public const string Page = "https://github.com/Wornox/Mangatan";
        public const string ListUrl = Page + "/releases/download/preview/builds.json";

        // In the folder of a build that has its own profile. publish.py looks for it too.
        private const string OwnProfileMark = "own-profile.txt";

        private static readonly HttpClient Http = MakeClient();
        private readonly string _source;

        // Builds are in "app-RUN" folders. "profile" next to them holds the data of
        // builds with their own profile and is never touched here.
        private readonly string _root = Path.Combine(
            Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "MangatanPreview");

        public Store(string source)
        {
            _source = source;
            Directory.CreateDirectory(_root);
        }

        private string SavedList => Path.Combine(_root, "builds.json");
        private string LastFile => Path.Combine(_root, "current.txt");
        private string Folder(Build b) => Path.Combine(_root, "app-" + b.run);
        private string Exe(Build b) => Path.Combine(Folder(b), "mangayomi.exe");

        public bool Has(Build b) => File.Exists(Exe(b));

        /// <summary>Run id of the build started last, or 0.</summary>
        public long Last
        {
            get
            {
                try { return long.Parse(File.ReadAllText(LastFile).Trim()); }
                catch (Exception e) when (e is IOException || e is FormatException || e is UnauthorizedAccessException) { return 0; }
            }
        }

        private static HttpClient MakeClient()
        {
            var client = new HttpClient { Timeout = Timeout.InfiniteTimeSpan };
            client.DefaultRequestHeaders.UserAgent.ParseAdd("MangatanBuilds/1.0");
            return client;
        }

        /// <summary>The published list, plus builds still on this PC that left it.</summary>
        public async Task<List<Build>> Fetch(Action<string> waiting)
        {
            var text = File.Exists(_source) ? File.ReadAllText(_source) : await FetchText(waiting);
            var builds = Parse(text);
            var known = new HashSet<long>(builds.Select(b => b.run));
            builds.AddRange(Saved().Where(b => !known.Contains(b.run) && Has(b)));
            File.WriteAllText(SavedList, new JavaScriptSerializer { MaxJsonLength = int.MaxValue }
                .Serialize(new BuildList { builds = builds }));
            return Sort(builds);
        }

        private async Task<string> FetchText(Action<string> waiting)
        {
            // Publishing a build replaces the file, and until that is done the page
            // answers 404. The copy is replaced at another time, so one of the two
            // is there. Several builds can be published in a row, so keep asking.
            var addresses = new[] { _source, _source.Replace("builds.json", "builds-copy.json") };
            var end = DateTime.UtcNow.AddSeconds(40);
            for (var attempt = 1; ; attempt++)
            {
                try
                {
                    using (var stop = new CancellationTokenSource(TimeSpan.FromSeconds(15)))
                    using (var answer = await Http.GetAsync(addresses[(attempt + 1) % 2], stop.Token))
                    {
                        if (answer.IsSuccessStatusCode) return await answer.Content.ReadAsStringAsync();
                        if (DateTime.UtcNow >= end)
                            throw new IOException($"GitHub answered {(int)answer.StatusCode} {answer.ReasonPhrase}.");
                    }
                }
                // Without a connection there is nothing to wait for.
                catch (HttpRequestException) when (attempt < 4) { }
                catch (OperationCanceledException)
                {
                    if (attempt >= 3) throw new IOException("GitHub did not answer in time.");
                }
                if (attempt == 2) waiting("Still looking. A new build may be on its way to the page...");
                await Task.Delay(attempt < 2 ? 300 : 2000);
            }
        }

        /// <summary>What can still be started without a connection.</summary>
        public List<Build> Offline() => Sort(Saved().Where(Has));

        private List<Build> Saved()
        {
            try { return Parse(File.ReadAllText(SavedList)); }
            catch (Exception e) when (e is IOException || e is ArgumentException || e is InvalidOperationException) { return new List<Build>(); }
        }

        private static List<Build> Parse(string text) =>
            new JavaScriptSerializer { MaxJsonLength = int.MaxValue }.Deserialize<BuildList>(text)
                .builds.Where(b => b.run > 0 && b.windows != null).ToList();

        private static List<Build> Sort(IEnumerable<Build> builds) =>
            builds.OrderByDescending(b => b.build).ThenByDescending(b => b.date, StringComparer.Ordinal).ToList();

        /// <summary>Downloads, checks and unpacks a build. Reports 0 to 1.</summary>
        public async Task Get(Build b, IProgress<double> progress, Action<string> step, CancellationToken stop)
        {
            var zip = Path.Combine(_root, "preview.zip");
            var unpacking = Path.Combine(_root, "unpacking");
            try
            {
                step("Downloading");
                var hash = await Fetch(b.windows, zip, progress, stop);
                if (!string.Equals(hash, b.windows.sha256, StringComparison.OrdinalIgnoreCase))
                    throw new InvalidDataException("The download is damaged. Try again.");

                step("Unpacking");
                await Task.Run(() =>
                {
                    Delete(unpacking);
                    ZipFile.ExtractToDirectory(zip, unpacking);
                    if (!File.Exists(Path.Combine(unpacking, "mangayomi.exe")))
                        throw new InvalidDataException("The download holds no app.");
                    stop.ThrowIfCancellationRequested();
                    Delete(Folder(b));
                    Directory.Move(unpacking, Folder(b));
                });
            }
            finally
            {
                File.Delete(zip);
                Delete(unpacking);
            }
        }

        private static async Task<string> Fetch(Download d, string path, IProgress<double> progress, CancellationToken stop)
        {
            using (var sha = SHA256.Create())
            using (var answer = await Http.GetAsync(d.url, HttpCompletionOption.ResponseHeadersRead, stop))
            {
                answer.EnsureSuccessStatusCode();
                using (var from = await answer.Content.ReadAsStreamAsync())
                using (var to = File.Create(path))
                {
                    var buffer = new byte[1 << 17];
                    long done = 0;
                    while (true)
                    {
                        // A stalled connection must end, but a slow one may go on.
                        var read = from.ReadAsync(buffer, 0, buffer.Length, stop);
                        if (await Task.WhenAny(read, Task.Delay(TimeSpan.FromSeconds(60), stop)) != read)
                        {
                            stop.ThrowIfCancellationRequested();
                            throw new IOException("The download stopped. Check the connection and try again.");
                        }
                        var count = await read;
                        if (count == 0) break;
                        sha.TransformBlock(buffer, 0, count, null, 0);
                        await to.WriteAsync(buffer, 0, count, stop);
                        done += count;
                        if (d.size > 0) progress.Report((double)done / d.size);
                    }
                    sha.TransformFinalBlock(buffer, 0, 0);
                    return BitConverter.ToString(sha.Hash).Replace("-", "");
                }
            }
        }

        public void Remove(Build b)
        {
            if (IsOpen(Folder(b))) throw new IOException("The build is open.");
            Delete(Folder(b));
        }

        /// <summary>
        /// Folders of all downloaded builds, also of those no longer in the list.
        /// Only "app-" and a number, so "profile" with its library is never one.
        /// </summary>
        public List<string> Downloaded() =>
            Directory.GetDirectories(_root, "app-*")
                .Where(f => Regex.IsMatch(Path.GetFileName(f), "^app-[0-9]+$")).ToList();

        /// <summary>Deletes the downloaded builds and returns how many are left.</summary>
        public int RemoveAll()
        {
            foreach (var folder in Downloaded().Where(f => !IsOpen(f)))
            {
                try { Delete(folder); }
                catch (Exception e) when (e is IOException || e is UnauthorizedAccessException) { }
            }
            return Downloaded().Count;
        }

        // Windows refuses to write to a program that runs. Without this check,
        // deleting would take away half of an open build before it fails.
        private static bool IsOpen(string folder)
        {
            var exe = Path.Combine(folder, "mangayomi.exe");
            if (!File.Exists(exe)) return false;
            try
            {
                using (File.Open(exe, FileMode.Open, FileAccess.ReadWrite, FileShare.None)) return false;
            }
            catch (Exception e) when (e is IOException || e is UnauthorizedAccessException) { return true; }
        }

        private static void Delete(string folder)
        {
            if (Directory.Exists(folder)) Directory.Delete(folder, true);
        }

        /// <summary>
        /// Whether an app that uses the same library as this build is open. Builds
        /// with a profile of their own share it with each other, all the rest may use
        /// the library of an installed app.
        /// </summary>
        public static bool LibraryInUse(Build b)
        {
            var used = false;
            foreach (var p in Process.GetProcessesByName("mangayomi"))
                using (p)
                {
                    var own = false;
                    try { own = File.Exists(Path.Combine(Path.GetDirectoryName(p.MainModule.FileName), OwnProfileMark)); }
                    catch (Exception e) when (e is Win32Exception || e is InvalidOperationException) { }
                    used |= own == b.ownProfile;
                }
            return used;
        }

        public void Start(Build b)
        {
            using (Process.Start(new ProcessStartInfo(Exe(b)) { WorkingDirectory = Folder(b), UseShellExecute = false })) { }
            File.WriteAllText(LastFile, b.run.ToString(CultureInfo.InvariantCulture));
        }
    }
}
