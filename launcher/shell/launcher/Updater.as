package
{
   import fcshell.Log;
   import fcshell.SaveBackup;
   import fcshell.Sha256;
   import flash.events.Event;
   import flash.events.HTTPStatusEvent;
   import flash.events.IOErrorEvent;
   import flash.events.ProgressEvent;
   import flash.events.SecurityErrorEvent;
   import flash.filesystem.File;
   import flash.net.URLLoader;
   import flash.net.URLLoaderDataFormat;
   import flash.net.URLRequest;
   import flash.net.URLRequestHeader;
   import flash.utils.ByteArray;

   /**
    * Update check against the project's GitHub releases. The latest release's tag (v0.6)
    * is compared with this app's versionLabel (0.5); if it is newer, its .apk asset is
    * downloaded into app storage, checked (size, and SHA-256 when GitHub gives one), and
    * handed to Android's package installer by the launcher (File.openWithDefaultApplication,
    * which AIR serves through its AIRFileProvider: declared in the app descriptor, with the
    * REQUEST_INSTALL_PACKAGES permission). Android only installs it over this app if it is
    * signed with the same key and has a higher versionNumber.
    *
    * GitHub only answers for a public repository: for a private one the check reports that
    * no release could be found.
    */
   public class Updater
   {
      public static const REPO:String = "BeattieBoy/FantasticContraptionAndroid";
      public static const RELEASES_PAGE:String = "https://github.com/" + REPO + "/releases";
      /** The latest-release API; tests point it at a local file. */
      public static var apiUrl:String = "https://api.github.com/repos/" + REPO + "/releases/latest";

      /** Where downloaded updates are kept until the next start. */
      public static function get dir() : File
      {
         return File.applicationStorageDirectory.resolvePath("updates");
      }

      /** Removes downloaded updates (installed or declined) from earlier runs. */
      public static function cleanUp() : void
      {
         try
         {
            if(dir.exists) dir.deleteDirectory(true);
         }
         catch(e:Error)
         {
            Log.write("updater cleanUp: " + e.message);
         }
      }

      /** True if version a (e.g. "v0.6", "0.5.1") is newer than version b. */
      public static function newer(a:String, b:String) : Boolean
      {
         var x:Array = parts(a), y:Array = parts(b);
         for(var i:int = 0; i < Math.max(x.length, y.length); i++)
         {
            var p:int = i < x.length ? x[i] : 0, q:int = i < y.length ? y[i] : 0;
            if(p != q) return p > q;
         }
         return false;
      }

      private static function parts(v:String) : Array
      {
         var m:Array = String(v).match(/\d+(\.\d+)*/);
         return m ? String(m[0]).split(".").map(function(s:String, ...a):int { return int(s); }) : [0];
      }

      /**
       * Looks up the latest release. Calls done(error:String, release:Object): release is
       * null when this version is already the latest, else
       * {version, title, url, name, size, sha256 (may be null)}.
       */
      public static function check(current:String, done:Function) : void
      {
         load(apiUrl, URLLoaderDataFormat.TEXT, null, function(err:String, data:*):void
         {
            if(err)
            {
               done(err == "HTTP 404" ? "no release found at " + RELEASES_PAGE + " (is the repository public?)" : err, null);
               return;
            }
            try
            {
               var r:Object = JSON.parse(String(data));
               var version:String = String(r.tag_name).replace(/^v/i, "");
               if(!newer(version, current))
               {
                  done(null, null);
                  return;
               }
               for each(var a:Object in r.assets)
               {
                  if(/\.apk$/i.test(a.name))
                  {
                     var digest:String = a.digest ? String(a.digest) : "";
                     done(null, {version: version, title: r.name || ("v" + version), url: a.browser_download_url,
                        name: a.name, size: Number(a.size), sha256: digest.indexOf("sha256:") == 0 ? digest.substr(7).toLowerCase() : null});
                     return;
                  }
               }
               done("version " + version + " has no .apk to download", null);
            }
            catch(e:Error)
            {
               done("unexpected answer from GitHub (" + e.message + ")", null);
            }
         });
      }

      /**
       * Downloads a release found by check() and checks it. Calls progress(fraction) while
       * downloading and done(error:String, apk:File).
       */
      public static function download(release:Object, progress:Function, done:Function) : void
      {
         load(release.url, URLLoaderDataFormat.BINARY, function(e:ProgressEvent):void
         {
            var total:Number = e.bytesTotal > 0 ? e.bytesTotal : release.size;
            if(total > 0) progress(Math.min(1, e.bytesLoaded / total));
         }, function(err:String, data:*):void
         {
            if(err)
            {
               done(err, null);
               return;
            }
            var bytes:ByteArray = data as ByteArray;
            if(bytes == null || bytes.length == 0 || (release.size > 0 && bytes.length != release.size))
            {
               done("the download was incomplete (" + (bytes ? bytes.length : 0) + " of " + release.size + " bytes)", null);
               return;
            }
            if(release.sha256 && Sha256.hex(bytes) != release.sha256)
            {
               done("the download was damaged (its SHA-256 doesn't match the release)", null);
               return;
            }
            try
            {
               cleanUp();
               var f:File = dir.resolvePath("ContraptionLauncher-" + release.version + ".apk");
               SaveBackup.write(f, bytes);
               done(null, f);
            }
            catch(e:Error)
            {
               done("couldn't save the download (" + e.message + ")", null);
            }
         });
      }

      private static function load(url:String, format:String, progress:Function, done:Function) : void
      {
         var req:URLRequest = new URLRequest(url);
         if(url.indexOf("https://api.github.com/") == 0)
         {
            req.requestHeaders = [new URLRequestHeader("Accept", "application/vnd.github+json")];
         }
         var loader:URLLoader = new URLLoader();
         loader.dataFormat = format;
         var status:int = 0;
         var finished:Boolean = false;
         var finish:Function = function(err:String):void
         {
            if(finished) return;
            finished = true;
            if(err) Log.write("updater: " + url + ": " + err);
            done(err, err ? null : loader.data);
         };
         loader.addEventListener(HTTPStatusEvent.HTTP_RESPONSE_STATUS, function(e:HTTPStatusEvent):void { status = e.status; });
         loader.addEventListener(Event.COMPLETE, function(e:Event):void
         {
            finish(status >= 400 ? "HTTP " + status : null);
         });
         loader.addEventListener(IOErrorEvent.IO_ERROR, function(e:IOErrorEvent):void
         {
            finish(status >= 400 ? "HTTP " + status : "no connection (" + e.text + ")");
         });
         loader.addEventListener(SecurityErrorEvent.SECURITY_ERROR, function(e:SecurityErrorEvent):void { finish(e.text); });
         if(progress != null) loader.addEventListener(ProgressEvent.PROGRESS, progress);
         loader.load(req);
      }
   }
}
