using System;
using System.Net;
using System.Threading;
using System.Windows;

namespace MangatanBuilds
{
    public partial class App : Application
    {
        private Mutex _single;

        private void OnStartup(object sender, StartupEventArgs e)
        {
            // Two of these could unpack into the same folder at once.
            _single = new Mutex(true, "MangatanBuilds.Window", out var first);
            if (!first)
            {
                MessageBox.Show("Mangatan Builds is already open.", "Mangatan Builds");
                Shutdown();
                return;
            }
            ServicePointManager.SecurityProtocol |= SecurityProtocolType.Tls12;
            new MainWindow(e.Args.Length > 0 ? e.Args[0] : Store.ListUrl).Show();
        }
    }
}
