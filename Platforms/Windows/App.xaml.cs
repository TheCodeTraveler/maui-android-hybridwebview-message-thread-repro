namespace Repro.WinUI;

public partial class App : MauiWinUIApplication
{
	public App()
	{
		AppDomain.CurrentDomain.UnhandledException += (_, e) => ReproLog.Write($"UNHANDLED (AppDomain) {e.ExceptionObject}");
		UnhandledException += (_, e) => ReproLog.Write($"UNHANDLED (WinUI) {e.Exception}");

		InitializeComponent();
	}

	protected override MauiApp CreateMauiApp() => MauiProgram.CreateMauiApp();
}
