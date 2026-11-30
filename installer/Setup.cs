using System;
using System.Diagnostics;
using System.IO;
using System.IO.Compression;
using System.Reflection;
using System.Text;
using System.Threading;
using System.Windows.Forms;
using System.Drawing;
[assembly: AssemblyTitle("FrameFlow Setup")]
[assembly: AssemblyDescription("FrameFlow one-click installer")]
[assembly: AssemblyProduct("FrameFlow")]
[assembly: AssemblyVersion("0.2.0.0")]
[assembly: AssemblyFileVersion("0.2.0.0")]
class Setup {
    static string logPath;
    static string cache;
    static string Q(string s){return "\""+s.Replace("\"","\\\"")+"\"";}
    static void Log(string line,Action<string> show){if(String.IsNullOrWhiteSpace(line))return; lock(typeof(Setup)){File.AppendAllText(logPath,line+Environment.NewLine,Encoding.UTF8);} if(show!=null)show(line);}
    static int Run(Action<string> show) {
        string tmp=Path.Combine(Path.GetTempPath(),"FrameFlow-Setup-"+Guid.NewGuid().ToString("N"));
        Directory.CreateDirectory(tmp);
        try {
            Log("准备安装...",show);
            string zip=Path.Combine(tmp,"payload.zip");
            using(Stream src=Assembly.GetExecutingAssembly().GetManifestResourceStream("payload.zip"))
            using(FileStream dst=File.Create(zip)){if(src==null)throw new Exception("安装包不完整");src.CopyTo(dst);}
            string dest=Path.Combine(tmp,"payload");
            ZipFile.ExtractToDirectory(zip,dest);
            string args="-NoProfile -ExecutionPolicy Bypass -File "+Q(Path.Combine(dest,"install-app.ps1"));
            if(!String.IsNullOrEmpty(cache))args+=" -CacheDir "+Q(cache);
            var psi=new ProcessStartInfo("powershell.exe",args){UseShellExecute=false,CreateNoWindow=true,RedirectStandardOutput=true,RedirectStandardError=true,StandardOutputEncoding=Encoding.UTF8,StandardErrorEncoding=Encoding.UTF8};
            using(var p=new Process()){p.StartInfo=psi;p.OutputDataReceived+=(s,e)=>Log(e.Data,show);p.ErrorDataReceived+=(s,e)=>Log(e.Data,show);p.Start();p.BeginOutputReadLine();p.BeginErrorReadLine();p.WaitForExit();return p.ExitCode;}
        }catch(Exception e){Log(e.Message,show);return 1;}
        finally{try{Directory.Delete(tmp,true);}catch{}}
    }
    [STAThread] static int Main(string[] args) {
        logPath=Path.Combine(Path.GetTempPath(),"FrameFlow-setup-"+DateTime.Now.ToString("yyyyMMdd-HHmmss")+"-"+Process.GetCurrentProcess().Id+".log");
        bool quiet=false;
        for(int i=0;i<args.Length;i++){
            if(args[i]=="--quiet")quiet=true;
            else if(args[i]=="--cache" && i+1<args.Length)cache=args[++i];
            else if(args[i]=="--log" && i+1<args.Length)logPath=args[++i];
        }
        if(quiet)return Run(null);
        Application.EnableVisualStyles();
        Application.SetCompatibleTextRenderingDefault(false);
        var f=new Form(){Text="FrameFlow 安装程序",ClientSize=new Size(470,310),FormBorderStyle=FormBorderStyle.FixedDialog,MaximizeBox=false,StartPosition=FormStartPosition.CenterScreen,Font=new Font("Microsoft YaHei UI",9F)};
        var heading=new Label(){Text="安装 FrameFlow",Font=new Font("Microsoft YaHei UI",17F,FontStyle.Bold),AutoSize=true,Location=new Point(22,18)};
        var desc=new Label(){Text="自动下载播放器和剪辑工具。装好后，右键视频 → 打开方式 → FrameFlow。\r\n首次安装需要联网，不会修改你现在的默认播放器。",Location=new Point(24,61),Size=new Size(420,68)};
        var progress=new ProgressBar(){Location=new Point(24,137),Size=new Size(422,9),Style=ProgressBarStyle.Continuous};
        var status=new TextBox(){Location=new Point(24,159),Size=new Size(422,91),Multiline=true,ReadOnly=true,ScrollBars=ScrollBars.Vertical,BorderStyle=BorderStyle.FixedSingle,BackColor=SystemColors.Window,Text="准备就绪。"};
        var button=new Button(){Text="一键安装",Location=new Point(322,264),Size=new Size(124,30)};
        bool running=false,finished=false;
        f.Controls.AddRange(new Control[]{heading,desc,progress,status,button});
        f.FormClosing+=(s,e)=>{if(running){e.Cancel=true;}};
        button.Click+=(s,e)=>{
            if(finished){f.Close();return;}
            if(running)return;
            running=true;button.Enabled=false;progress.Style=ProgressBarStyle.Marquee;status.Clear();
            var th=new Thread(()=>{
                int rc=Run(line=>{try{f.BeginInvoke((Action)(()=>{status.AppendText(line+Environment.NewLine);}));}catch{}});
                f.BeginInvoke((Action)(()=>{running=false;finished=rc==0;progress.Style=ProgressBarStyle.Continuous;progress.Value=finished?100:0;button.Enabled=true;button.Text=finished?"完成":"重试";status.AppendText(finished?"安装完成！现在可以右键视频选择 FrameFlow。":"安装失败。详细日志："+logPath);}));
            });th.IsBackground=true;th.Start();
        };
        Application.Run(f);return finished?0:1;
    }
}