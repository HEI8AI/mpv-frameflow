using System;
using System.Diagnostics;
using System.IO;
using System.Text;
using System.Windows.Forms;
using System.Reflection;
[assembly: AssemblyTitle("FrameFlow")]
[assembly: AssemblyDescription("FrameFlow video player and clip editor")]
[assembly: AssemblyProduct("FrameFlow")]
[assembly: AssemblyVersion("0.2.0.0")]
[assembly: AssemblyFileVersion("0.2.0.0")]
class FrameFlow {
    static string Q(string value) {
        var b = new StringBuilder("\"");
        int slash = 0;
        foreach(char c in value) {
            if(c=='\\') { slash++; continue; }
            if(c=='"') { b.Append('\\',slash*2+1).Append('"'); }
            else { b.Append('\\',slash).Append(c); }
            slash=0;
        }
        return b.Append('\\',slash*2).Append('"').ToString();
    }
    [STAThread] static void Main(string[] args) {
        string root=AppDomain.CurrentDomain.BaseDirectory;
        try {
            if(args.Length==1 && args[0]=="--uninstall") {
                if(MessageBox.Show("卸载 FrameFlow？不会删除你的视频。","FrameFlow",MessageBoxButtons.YesNo,MessageBoxIcon.Question)!=DialogResult.Yes) return;
                string temp=Path.Combine(Path.GetTempPath(),"FrameFlow-uninstall-"+Guid.NewGuid().ToString("N")+".ps1");
                File.Copy(Path.Combine(root,"uninstall-app.ps1"),temp);
                Process.Start(new ProcessStartInfo("powershell.exe","-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File "+Q(temp)+" -InstallDir "+Q(root.TrimEnd('\\'))){UseShellExecute=false,CreateNoWindow=true});
                return;
            }
            if(args.Length==0) {
                Application.EnableVisualStyles();
                using(var dlg=new OpenFileDialog()) {
                    dlg.Title="打开视频";
                    dlg.Filter="视频和音频|*.mp4;*.mkv;*.mov;*.avi;*.webm;*.m4v;*.ts;*.wmv;*.flv;*.mp3;*.wav;*.m4a|所有文件|*.*";
                    dlg.Multiselect=true;
                    if(dlg.ShowDialog()!=DialogResult.OK)return;
                    args=dlg.FileNames;
                }
            }
            string player=Path.Combine(root,"player","mpv.exe");
            string profile=Path.Combine(root,"profile");
            string ffmpeg=Path.Combine(root,"ffmpeg","bin");
            if(!File.Exists(player)||!File.Exists(Path.Combine(ffmpeg,"ffmpeg.exe")))throw new FileNotFoundException("安装文件不完整，请重新运行安装包。");
            var a=new StringBuilder("--config-dir="+Q(profile)+" --");
            foreach(string path in args)a.Append(" ").Append(Q(path));
            var start=new ProcessStartInfo(player,a.ToString()){UseShellExecute=false,WorkingDirectory=root};
            start.EnvironmentVariables["PATH"]=ffmpeg+";"+(Environment.GetEnvironmentVariable("PATH")??"");
            Process.Start(start);
        } catch(Exception e){MessageBox.Show(e.Message,"FrameFlow",MessageBoxButtons.OK,MessageBoxIcon.Error);}
    }
}