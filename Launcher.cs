// ClaudeLimitTray.exe: gömülü ClaudeLimitTray.ps1'i kendi süreci içinde çalıştırır (powershell.exe açmaz).
using System;
using System.IO;
using System.Management.Automation;
using System.Management.Automation.Runspaces;
using System.Reflection;
using System.Runtime.Versioning;
using System.Threading;
using System.Windows.Forms;

[assembly: AssemblyTitle("Claude Limit Tray")]
[assembly: AssemblyProduct("Claude Limit Tray")]
[assembly: AssemblyVersion("1.1.0.0")]
[assembly: TargetFramework(".NETFramework,Version=v4.8")]

static class Launcher
{
    [STAThread]
    static void Main()
    {
        try
        {
            string script;
            using (var r = new StreamReader(Assembly.GetExecutingAssembly().GetManifestResourceStream("ClaudeLimitTray.ps1")))
                script = r.ReadToEnd();
            using (var rs = RunspaceFactory.CreateRunspace())
            {
                rs.ApartmentState = ApartmentState.STA;
                rs.ThreadOptions = PSThreadOptions.UseCurrentThread;
                rs.Open();
                Runspace.DefaultRunspace = rs; // WinForms olayları bu runspace'te çalışır
                using (var ps = PowerShell.Create())
                {
                    ps.Runspace = rs;
                    ps.AddScript(script).AddParameter("ExePath", Application.ExecutablePath);
                    ps.Invoke();
                }
            }
        }
        catch (Exception e)
        {
            MessageBox.Show(e.Message, "Claude Limit Tray", MessageBoxButtons.OK, MessageBoxIcon.Error);
        }
    }
}
