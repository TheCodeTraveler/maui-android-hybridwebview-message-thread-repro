namespace Repro;

public static class MauiProgram
{
	public static MauiApp CreateMauiApp() => MauiApp.CreateBuilder().UseMauiApp<App>().Build();
}

public class App : Application
{
	// CI picks the case; a plain run shows the bug
	public static string Case { get; set; } = Environment.GetEnvironmentVariable("REPRO_CASE") ?? "label";

	protected override Window CreateWindow(IActivationState? activationState) => new(new WebPage(Case));
}

public class WebPage : ContentPage
{
	readonly string _reproCase;
	readonly Label _status = new() { Text = "Waiting for the web page. If the app closes by itself, you have reproduced the crash." };

	public WebPage(string reproCase)
	{
		_reproCase = reproCase;
		ReproLog.Write($"case={reproCase} START");

		var webView = new HybridWebView();
		webView.RawMessageReceived += reproCase switch
		{
			"label" => SetLabelText,
			"alert" => ShowAlert,
			"control" => OnlyLog,
			"workaround" => SetLabelTextOnMainThread,
			"alert-workaround" => ShowAlertOnMainThread,
			_ => throw new ArgumentException($"Unknown case: {reproCase}")
		};

		var grid = new Grid { Padding = 20, RowSpacing = 10, RowDefinitions = [new(GridLength.Auto), new(GridLength.Auto), new(GridLength.Star)] };
		grid.Add(new Label { Text = $"Case: {reproCase}" });
		grid.Add(_status, 0, 1);
		grid.Add(webView, 0, 2);
		Content = grid;

		Loaded += async (_, _) =>
		{
			await Task.Delay(TimeSpan.FromSeconds(10));
			ReproLog.Write($"case={reproCase} ALIVE after 10 s");
		};
	}

	// What an app developer would write first
	void SetLabelText(object? sender, HybridWebViewRawMessageReceivedEventArgs e)
	{
		LogThread();
		_status.Text = $"The web page says: {e.Message}";
		LogDone();
	}

	// The sample on the HybridWebView page of the .NET MAUI docs
	async void ShowAlert(object? sender, HybridWebViewRawMessageReceivedEventArgs e)
	{
		LogThread();
		await DisplayAlertAsync("Raw Message Received", e.Message, "OK");
		LogDone();
	}

	void OnlyLog(object? sender, HybridWebViewRawMessageReceivedEventArgs e)
	{
		LogThread();
		LogDone();
	}

	void SetLabelTextOnMainThread(object? sender, HybridWebViewRawMessageReceivedEventArgs e)
	{
		LogThread();
		Dispatcher.Dispatch(() =>
		{
			_status.Text = $"The web page says: {e.Message}";
			LogDone();
		});
	}

	async void ShowAlertOnMainThread(object? sender, HybridWebViewRawMessageReceivedEventArgs e)
	{
		LogThread();
		await Dispatcher.DispatchAsync(() => DisplayAlertAsync("Raw Message Received", e.Message, "OK"));
		LogDone();
	}

	void LogThread() => ReproLog.Write($"case={_reproCase} RECEIVED mainThread={MainThread.IsMainThread}");

	void LogDone() => ReproLog.Write($"case={_reproCase} HANDLED");
}

public static class ReproLog
{
	public static void Write(string message)
	{
		var line = $"HYBRIDREPRO {message}";
#if ANDROID
		Android.Util.Log.Info("HYBRIDREPRO", line);
#else
		Console.WriteLine(line);
#endif
		// A Windows app has no console, so CI reads a file
		if (Environment.GetEnvironmentVariable("REPRO_LOG") is string path)
		{
			File.AppendAllText(path, line + Environment.NewLine);
		}
	}
}
