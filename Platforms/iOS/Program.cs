using ObjCRuntime;
using UIKit;

namespace Repro;

public class Program
{
	static void Main(string[] args)
	{
		// iOS prints only the rethrow site, so this records where the exception came from
		Runtime.MarshalManagedException += (_, e) => ReproLog.Write($"UNHANDLED {e.Exception}");

		UIApplication.Main(args, null, typeof(AppDelegate));
	}
}
