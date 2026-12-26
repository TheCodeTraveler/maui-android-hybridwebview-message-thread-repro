# .NET MAUI: `HybridWebView.RawMessageReceived` is raised on a background thread on Android

Reported as [dotnet/maui#42498](https://github.com/dotnet/maui/issues/42498).

```csharp
webView.RawMessageReceived += (_, e) => status.Text = e.Message; // crashes on Android
```

On Android, the event is raised on a background thread.
A handler that updates the UI crashes the app. iOS and Windows raise it on the main thread.

## Run it

With an Android emulator running:

```sh
dotnet build -t:Run -f net11.0-android
```

The web page sends a message as soon as it loads, and the handler sets a `Label`. The app closes.

## Results

| Case | What the handler does | Android | iOS | Windows |
| --- | --- | --- | --- | --- |
| `label` | Sets `Label.Text` | **Crashes** | Works | Works |
| `alert` | Awaits `DisplayAlertAsync`, as the .NET MAUI docs sample does | **Crashes** | Works | Works |
| `control` | Only writes to the log | Works | Works | Works |
| `workaround` | Sets `Label.Text` inside `Dispatcher.Dispatch` | Works | Works | Works |
| `alert-workaround` | Awaits `Dispatcher.DispatchAsync(() => DisplayAlertAsync(...))` | Works | Works | Works |

The log line `RECEIVED mainThread=` shows the thread: `False` on Android, `True` on iOS.

To run other cases, build in Release and pass their names to the CI script:

```sh
dotnet build Repro.csproj -c Release -f net11.0-android -r android-arm64
bash ci/run-android.sh control alert
```

Use `-r android-x64` for an x64 emulator.

Versions: .NET SDK 11.0.100, workload set 11.0.100.1, Microsoft.Maui.Controls 11.0.20. Android API 36.1 emulator, iOS 27.2 simulator.

[CI run with these results](https://github.com/TheCodeTraveler/maui-android-hybridwebview-message-thread-repro/actions/runs/51906076636) (Windows: `windows-latest`, Windows Server 2025)
