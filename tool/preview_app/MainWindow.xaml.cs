using System;
using System.Collections.Generic;
using System.ComponentModel;
using System.Diagnostics;
using System.IO;
using System.Linq;
using System.Net.Http;
using System.Threading;
using System.Threading.Tasks;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Input;

namespace MangatanBuilds
{
    public partial class MainWindow : Window
    {
        private readonly Store _store;
        private List<Build> _builds = new List<Build>();
        private CancellationTokenSource _work;
        private bool _online;

        public MainWindow(string source)
        {
            InitializeComponent();
            _store = new Store(source);
            Loaded += async (s, e) => await Reload();
        }

        private Build Selected => List.SelectedItem as Build;

        private async Task Reload()
        {
            RefreshButton.IsEnabled = false;
            ListNote.Text = "Looking for builds...";
            try
            {
                _builds = await _store.Fetch(text => ListNote.Text = text);
                _online = true;
                ListNote.Text = _builds.Count == 0 ? "No builds have been published yet." : "Newest first.";
            }
            catch (Exception e) when (Expected(e))
            {
                _builds = _store.Offline();
                _online = false;
                // The innermost message is the one that names the cause.
                ListNote.Text = (_builds.Count == 0
                    ? "Could not get the list. Check the connection, then press Refresh."
                    : "Could not get the list. These builds are on this PC and still start.")
                    + "\n\nReason: " + e.GetBaseException().Message;
            }
            RefreshButton.IsEnabled = true;
            ShowList(Selected?.run ?? _builds.FirstOrDefault()?.run ?? 0);
        }

        private void ShowList(long select)
        {
            var newest = _builds.FirstOrDefault();
            foreach (var b in _builds)
            {
                var marks = new List<string>();
                if (_online && b == newest) marks.Add("Newest");
                if (b.Merged) marks.Add("Merged");
                if (b.run == _store.Last) marks.Add("Started last");
                if (_store.Has(b)) marks.Add("On this PC");
                if (!b.ownProfile) marks.Add("Your real library");
                b.Mark = string.Join("  ·  ", marks);
            }
            List.ItemsSource = null;
            List.ItemsSource = _builds;
            List.SelectedItem = _builds.FirstOrDefault(b => b.run == select) ?? newest;
            RemoveAllButton.IsEnabled = _work == null && _store.Downloaded().Count > 0;
        }

        private void OnSelect(object sender, SelectionChangedEventArgs e)
        {
            var b = Selected;
            Details.Visibility = b == null ? Visibility.Hidden : Visibility.Visible;
            if (b == null) return;
            List.ScrollIntoView(b);
            Heading.Text = b.title;
            Facts.Text = $"{b.Name}  ·  {b.Source}  ·  {b.When}\n" + (b.ownProfile
                ? "Has its own library, apart from every other Mangatan or Mangayomi."
                : "Uses the library in Documents, the one the original Mangatan and Mangayomi use.");
            Test.Text = string.IsNullOrWhiteSpace(b.test) ? "No test notes were written for this build." : b.test;
            Changes.Text = b.changes;
            Changes.Visibility = ChangesHeading.Visibility =
                string.IsNullOrWhiteSpace(b.changes) ? Visibility.Collapsed : Visibility.Visible;
            if (_work == null) ShowReady();
        }

        private void ShowReady()
        {
            var b = Selected;
            if (b == null) return;
            var here = _store.Has(b);
            StartButton.Content = here ? "Start" : "Download and start";
            StartButton.IsEnabled = true;
            RemoveButton.Visibility = here ? Visibility.Visible : Visibility.Collapsed;
            CancelButton.Visibility = Progress.Visibility = Visibility.Collapsed;

            var last = _builds.FirstOrDefault(x => x.run == _store.Last);
            Status.Text = last != null && b.build < last.build && b.ownProfile == last.ownProfile
                ? $"This is older than build {last.build}, which you started last. Both use the same library, so make a backup in the app first."
                : here ? "Ready to start." : $"Download size: {b.windows.size / 1000000} MB.";
        }

        private async void OnStart(object sender, RoutedEventArgs e) => await StartSelected();

        private async void OnDoubleClick(object sender, MouseButtonEventArgs e)
        {
            if ((e.OriginalSource as FrameworkElement)?.DataContext is Build) await StartSelected();
        }

        private async Task StartSelected()
        {
            var b = Selected;
            if (b == null || _work != null) return;
            _work = new CancellationTokenSource();
            StartButton.IsEnabled = RemoveAllButton.IsEnabled = false;
            RemoveButton.Visibility = Visibility.Collapsed;
            string problem = null;
            try
            {
                if (!_store.Has(b))
                {
                    CancelButton.Visibility = Progress.Visibility = Visibility.Visible;
                    Progress.Value = 0;
                    var step = "";
                    await _store.Get(b,
                        new Progress<double>(p =>
                        {
                            if (step != "Downloading") return;
                            Progress.Value = p;
                            Status.Text = $"Downloading build {b.build}: {p:P0} of {b.windows.size / 1000000} MB";
                        }),
                        s =>
                        {
                            step = s;
                            Status.Text = $"{s} build {b.build}...";
                            Progress.IsIndeterminate = s == "Unpacking";
                            CancelButton.IsEnabled = s == "Downloading";
                        },
                        _work.Token);
                }
                if (Store.LibraryInUse(b))
                    problem = b.ownProfile
                        ? "Another test build is open. Close it, then press Start. Two at once would use the same library."
                        : "Mangatan or Mangayomi is open. Close it, then press Start. This build may use the same library.";
                else
                    _store.Start(b);
            }
            catch (OperationCanceledException) { problem = "Download cancelled."; }
            catch (Exception ex) when (Expected(ex)) { problem = "That did not work: " + ex.Message; }
            _work.Dispose();
            _work = null;
            Progress.IsIndeterminate = false;
            CancelButton.IsEnabled = true;
            ShowList(Selected?.run ?? b.run);
            ShowReady();
            Status.Text = problem ?? $"Build {b.build} is starting.";
        }

        private void OnCancel(object sender, RoutedEventArgs e) => _work?.Cancel();

        private void OnRemove(object sender, RoutedEventArgs e)
        {
            var b = Selected;
            string problem = null;
            try { _store.Remove(b); }
            catch (Exception ex) when (Expected(ex)) { problem = "Could not remove it. Close the app if this build is open, then try again."; }
            ShowList(b.run);
            Status.Text = problem ?? "Removed from this PC. Your library is not touched.";
        }

        private async void OnRemoveAll(object sender, RoutedEventArgs e)
        {
            var count = _store.Downloaded().Count;
            var answer = MessageBox.Show(this,
                $"Delete {Builds(count)} from this PC?\n\nYour libraries and settings stay, and you can download a build again.",
                "Mangatan Builds", MessageBoxButton.YesNo, MessageBoxImage.Question, MessageBoxResult.No);
            if (answer != MessageBoxResult.Yes || _work != null) return;

            // Counts as work, so that nothing starts a build that is being deleted.
            _work = new CancellationTokenSource();
            StartButton.IsEnabled = RemoveAllButton.IsEnabled = RefreshButton.IsEnabled = false;
            RemoveButton.Visibility = Visibility.Collapsed;
            Status.Text = ListNote.Text = "Deleting...";
            var left = await Task.Run(() => _store.RemoveAll());
            _work.Dispose();
            _work = null;
            RefreshButton.IsEnabled = true;
            if (!_online) _builds = _store.Offline();
            ShowList(Selected?.run ?? 0);
            ShowReady();
            ListNote.Text = left == 0
                ? $"Deleted {Builds(count)}."
                : $"Deleted {Builds(Math.Max(0, count - left))}. {Builds(left)} could not be deleted. Close the app if it is open, then try again.";
        }

        private static string Builds(int count) => count == 1 ? "1 downloaded build" : $"{count} downloaded builds";

        private void OnWeb(object sender, RoutedEventArgs e) =>
            Process.Start(Store.Page + (Selected.Merged ? "/pulls?q=is%3Amerged" : "/pull/" + Selected.pr))?.Dispose();

        private async void OnRefresh(object sender, RoutedEventArgs e) => await Reload();

        private void OnClosing(object sender, CancelEventArgs e) => _work?.Cancel();

        private static bool Expected(Exception e) =>
            e is IOException || e is HttpRequestException || e is OperationCanceledException ||
            e is UnauthorizedAccessException || e is InvalidDataException || e is Win32Exception ||
            e is ArgumentException || e is InvalidOperationException;
    }
}
