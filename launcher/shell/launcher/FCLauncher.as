package
{
   import fcshell.GameFiles;
   import fcshell.Log;
   import fcshell.SaveBackup;
   import fcshell.Screen;
   import fcshell.Sha256;
   import fcshell.Zip;
   import fcshell.ui.IconButton;
   import fcshell.ui.PillButton;
   import fcshell.ui.UI;
   import flash.desktop.NativeApplication;
   import flash.display.Bitmap;
   import flash.display.BitmapData;
   import flash.display.PNGEncoderOptions;
   import flash.display.DisplayObject;
   import flash.display.GradientType;
   import flash.display.Loader;
   import flash.display.Shape;
   import flash.display.Sprite;
   import flash.events.Event;
   import flash.events.IOErrorEvent;
   import flash.events.InvokeEvent;
   import flash.events.PermissionEvent;
   import flash.permissions.PermissionStatus;
   import flash.events.MouseEvent;
   import flash.filesystem.File;
   import flash.filters.DropShadowFilter;
   import flash.geom.Matrix;
   import flash.net.FileFilter;
   import flash.net.URLRequest;
   import flash.system.ApplicationDomain;
   import flash.system.Capabilities;
   import flash.system.LoaderContext;
   import flash.text.TextField;
   import flash.text.TextFieldAutoSize;
   import flash.text.TextFormatAlign;
   import flash.utils.ByteArray;
   import flash.utils.setTimeout;

   /**
    * The app's entry point: a home screen to pick a game, and first-run import of the
    * player's own game files (the app contains none of either game).
    *
    * A chosen game's shell (Contraption.swf = FC1Shell, FantasticContraption2.swf = FC2Shell)
    * is loaded into a fresh application domain - the two games use the same class names - and
    * started. The game's Quit button shuts it down and comes back to this home screen.
    *
    * Test arguments (adl):  --import <folder>  --game fc1|fc2  [--selftest <out> <scenario>]
    *                        --updatetest <release API url> <yes|no>
    */
   [SWF(width="1136", height="640", backgroundColor="#6FB6F2", frameRate="30")]
   public class FCLauncher extends Sprite
   {
      private static const SHELLS:Object = {fc1: "Contraption.swf", fc2: "FantasticContraption2.swf"};

      private var home:Sprite = new Sprite();
      private var status:TextField;
      private var importMessage:String;
      private var args:Array = [];
      private var dialog:Sprite;
      private var gameLoader:Loader;
      /** A game has run in this session (its saves may be cached in memory). */
      private var gamePlayed:Boolean;

      public function FCLauncher()
      {
         // A staged save import must be applied before anything opens a SharedObject.
         try
         {
            importMessage = SaveBackup.applyPendingImport();
         }
         catch(e:Error)
         {
            Log.write("applyPendingImport: " + e.getStackTrace());
         }
         Updater.cleanUp();
         Screen.init(this);
         addChild(home);
         buildHome();
         Screen.events.addEventListener(Event.RESIZE, function(e:Event):void
         {
            if(home.parent)
            {
               var msg:String = status ? status.text : "";
               buildHome();
               if(msg) say(msg);
            }
         });
         if(importMessage) say(importMessage);
         NativeApplication.nativeApplication.addEventListener(InvokeEvent.INVOKE, onInvoke);
      }

      private function onInvoke(e:InvokeEvent) : void
      {
         NativeApplication.nativeApplication.removeEventListener(InvokeEvent.INVOKE, onInvoke);
         args = e.arguments;
         var i:int = args.indexOf("--scantest");
         if(i >= 0)
         {
            scanTest(args.slice(i + 1));
            return;
         }
         i = args.indexOf("--savetest");
         if(i >= 0 && args.length > i + 1)
         {
            saveTest(args[i + 1]);
            return;
         }
         i = args.indexOf("--updatetest");
         if(i >= 0 && args.length > i + 2)
         {
            // --updatetest <latest-release API url or file url> <yes|no>: check, download if
            // newer and answered yes (without opening the installer), log the outcome, exit.
            Updater.apiUrl = args[i + 1];
            checkForUpdates(args[i + 2] == "yes", function(result:String):void
            {
               Log.write("UPDATETEST " + result + " | status: " + status.text.replace(/\n/g, " "));
               NativeApplication.nativeApplication.exit(0);
            });
            return;
         }
         i = args.indexOf("--homeshot");
         if(i >= 0 && args.length > i + 1)
         {
            var shotPath:String = args[i + 1];
            setTimeout(function():void
            {
               var bd:BitmapData = new BitmapData(stage.stageWidth, stage.stageHeight, false, 0);
               bd.draw(stage);
               SaveBackup.write(new File(shotPath), bd.encode(bd.rect, new PNGEncoderOptions()));
               NativeApplication.nativeApplication.exit(0);
            }, 2500);
         }
         i = args.indexOf("--import");
         if(i >= 0 && args.length > i + 1)
         {
            importResults(GameFiles.scanFolder(new File(args[i + 1])), true);
         }
         i = args.indexOf("--game");
         if(i >= 0 && args.length > i + 1)
         {
            launch(args[i + 1]);
         }
      }

      /** Test: scan each folder/zip path given and log what would be imported, then exit. */
      private function scanTest(paths:Array) : void
      {
         var out:Array = [];
         for each(var p:String in paths)
         {
            try
            {
               var f:File = new File(p);
               var results:Array = f.isDirectory ? GameFiles.scanFolder(f) : GameFiles.scanZip(SaveBackup.read(f));
               var desc:Array = results.map(function(r:Object, ...a):String {
                  return r.game.id + "(files=" + r.files.length + " missing=[" + r.missing.join(",") + "] optionalMissing=[" + r.optionalMissing.join(",") + "] unknown=[" + GameFiles.unknownFiles(r).join(",") + "] icon=" + (r.icon != null) + ")";
               });
               out.push(f.name + ": " + (desc.length ? desc.join(" ") : "nothing found"));
            }
            catch(err:Error)
            {
               out.push(p + ": ERROR " + err.message);
            }
         }
         Log.write("SCANTEST " + out.join(" || "));
         NativeApplication.nativeApplication.exit(0);
      }

      /**
       * Test: export all saves, delete both games' saves, restore the export the way the
       * Import button does, and check every file came back byte-for-byte. Then exit.
       */
      private function saveTest(outPath:String) : void
      {
         var out:File = new File(outPath);
         out.createDirectory();
         var log:Array = [];
         var snapshot:Function = function():Object
         {
            var o:Object = {};
            var root:File = SaveBackup.soDir();
            var walk:Function = function(d:File):void
            {
               for each(var f:File in d.getDirectoryListing())
               {
                  if(f.isDirectory) walk(f);
                  else if(f.extension == "sol" && f.name != "fcshell_locator.sol") o[root.getRelativePath(f)] = Sha256.hex(SaveBackup.read(f));
               }
            };
            walk(root);
            return o;
         };
         var before:Object = snapshot();
         var names:Array = [];
         for(var k:String in before) names.push(k + (SaveBackup.gameOf(k) ? " [" + SaveBackup.gameOf(k) + "]" : ""));
         log.push("saves before: " + names.sort().join(", "));
         var zip:ByteArray = SaveBackup.exportZip();
         SaveBackup.write(out.resolvePath("export.zip"), zip);
         log.push("exported " + Zip.read(zip).length + " entries (" + zip.length + " bytes)");
         // Wipe both games' saves.
         var root:File = SaveBackup.soDir();
         for(k in before) if(SaveBackup.gameOf(k)) root.resolvePath(k).deleteFile();
         var left:int = 0;
         for(k in snapshot()) left++;
         log.push("after wipe: " + left + " save files left (launcher's own)");
         restoreSaves(zip, "the test backup", true);
         var after:Object = snapshot();
         var same:int = 0, diff:Array = [];
         for(k in before)
         {
            if(after[k] == before[k]) same++;
            else diff.push(k);
         }
         log.push("restored identical: " + same + " / missing or different: [" + diff.join(", ") + "]");
         log.push("status line: " + status.text);
         log.push("undo button shown: " + (home.getChildByName("undoImportButton") != null));
         var bd:BitmapData = new BitmapData(stage.stageWidth, stage.stageHeight, false, 0);
         bd.draw(stage);
         SaveBackup.write(out.resolvePath("home-saves.png"), bd.encode(bd.rect, new PNGEncoderOptions()));
         SaveBackup.write(out.resolvePath("result.txt"), stringBytes(log.join(String.fromCharCode(10))));
         NativeApplication.nativeApplication.exit(0);
      }

      private static function stringBytes(t:String) : ByteArray
      {
         var b:ByteArray = new ByteArray();
         b.writeUTFBytes(t);
         return b;
      }

      // ------------------------------------------------------------------ home screen

      private function buildHome() : void
      {
         home.removeChildren();
         var m:Matrix = new Matrix();
         // Sky and hill across the whole screen, also beyond the 1136x640 layout on wide screens.
         var L:Number = Screen.left, R:Number = Screen.right, T:Number = Screen.top, B:Number = Screen.bottom;
         m.createGradientBox(R - L, B - T, Math.PI / 2, L, T);
         home.graphics.clear();
         home.graphics.beginGradientFill(GradientType.LINEAR, [0x8CCBFA, 0x4E9BE6], [1, 1], [0, 255], m);
         home.graphics.drawRect(L, T, R - L, B - T);
         home.graphics.endFill();
         // Rolling hill.
         home.graphics.beginFill(0x3DBA3A);
         home.graphics.moveTo(L, 560);
         home.graphics.curveTo((L + R) / 2, 470, R, 560);
         home.graphics.lineTo(R, B);
         home.graphics.lineTo(L, B);
         home.graphics.endFill();

         var title:TextField = UI.text("Contraption Launcher", 38, 0xFFFFFF, false, true);
         title.filters = [new DropShadowFilter(2, 60, 0x1B2F8F, 0.6, 4, 4)];
         title.x = (1136 - title.width) / 2;
         title.y = 26;
         home.addChild(title);

         var x:int = 1136 / 2 - 330;
         for each(var g:Object in GameFiles.GAMES)
         {
            var tile:Sprite = makeTile(g);
            tile.x = x;
            tile.y = 100;
            home.addChild(tile);
            x += 360;
         }

         // Game files row.
         var rowY:int = 440;
         addLabel("Game files", rowY);
         addButton("Locate game folder", 1136 / 2 - 255, rowY, 250, pickFolder).name = "locateButton";
         addButton("Import game .zip", 1136 / 2 + 5, rowY, 250, pickZip);
         // Saves row (both games, FC1's downloaded levels and settings).
         rowY = 496;
         addLabel("Saves", rowY);
         var undo:File = SaveBackup.latestAutoBackup;
         var w:int = undo ? 190 : 250;
         var x0:int = undo ? 1136 / 2 - 290 : 1136 / 2 - 255;
         addButton("Export saves", x0, rowY, w, exportSaves).name = "exportSavesButton";
         addButton("Import saves", x0 + w + 10, rowY, w, importSaves).name = "importSavesButton";
         if(undo)
         {
            addButton("Undo import", x0 + 2 * (w + 10), rowY, w, function():void
            {
               restoreSaves(SaveBackup.read(undo), "your saves from before the last import");
            }).name = "undoImportButton";
         }

         var quit:PillButton = new PillButton("Quit", 120, 44);
         quit.name = "quitAppButton";
         quit.x = Screen.right - 120 - 24;
         quit.y = 20;
         quit.addEventListener(MouseEvent.CLICK, function(e:MouseEvent):void { NativeApplication.nativeApplication.exit(0); });
         home.addChild(quit);

         var update:PillButton = new PillButton("Check for updates", 210, 44);
         update.name = "updateButton";
         update.x = Screen.left + 24;
         update.y = 20;
         update.addEventListener(MouseEvent.CLICK, function(e:MouseEvent):void { checkForUpdates(); });
         home.addChild(update);

         var ver:TextField = UI.text("v" + appVersion, 13, 0xFFFFFF, false, true);
         ver.name = "versionLabel";
         ver.alpha = 0.8;
         ver.x = Screen.right - ver.width - 12;
         ver.y = 640 - ver.height - 8;
         home.addChild(ver);

         status = UI.text("", 15, 0xFFFFFF, false, true);
         status.filters = [new DropShadowFilter(1, 60, 0x0A3A0A, 0.9, 3, 3, 3)];
         status.y = 556;
         home.addChild(status);
         if(!GameFiles.installed("fc1") && !GameFiles.installed("fc2"))
         {
            say("This launcher doesn't include the games. Copy the \"Fantastic Contraption Classic\" folder from your Steam\n" +
               "install (Steam: right-click the game > Manage > Browse local files) to this device, then tap Locate game folder.");
         }
      }

      private var updating:Boolean;

      /**
       * Checks GitHub for a newer release; if there is one, offers to download it and opens
       * Android's installer on it. autoAnswer (tests only): answer the offer without asking.
       */
      private function checkForUpdates(autoAnswer:* = undefined, installed:Function = null) : void
      {
         if(updating) return;
         updating = true;
         say("Checking for updates...");
         Updater.check(appVersion, function(err:String, release:Object):void
         {
            if(err)
            {
               updating = false;
               say("Couldn't check for updates: " + err + ".");
               if(installed != null) installed("check failed: " + err);
               return;
            }
            if(release == null)
            {
               updating = false;
               say("You have the latest version (v" + appVersion + ").");
               if(installed != null) installed("up to date");
               return;
            }
            var go:Function = function(yes:Boolean):void
            {
               if(!yes)
               {
                  updating = false;
                  say("Update to v" + release.version + " skipped.");
                  if(installed != null) installed("declined");
                  return;
               }
               say("Downloading v" + release.version + "...");
               Updater.download(release, function(f:Number):void
               {
                  say("Downloading v" + release.version + "... " + Math.round(f * 100) + "%");
               }, function(err:String, apk:File):void
               {
                  updating = false;
                  if(err)
                  {
                     say("Couldn't download the update: " + err + ".");
                     if(installed != null) installed("download failed: " + err);
                     return;
                  }
                  Log.write("update downloaded: " + apk.nativePath + " (" + apk.size + " bytes)");
                  if(installed != null)
                  {
                     installed("downloaded " + apk.name + " " + apk.size);
                     return;
                  }
                  openInstaller(apk, release.version);
               });
            };
            if(autoAnswer !== undefined)
            {
               go(Boolean(autoAnswer));
               return;
            }
            say("");
            ask("Version " + release.version + " is available (you have " + appVersion + ").\n\n" +
               "Download it (about " + Math.max(1, Math.round(release.size / 1048576)) + " MB) and update?\n" +
               "Your games and saves stay as they are.", go, "Update", "Not now");
         });
      }

      private function openInstaller(apk:File, version:String) : void
      {
         try
         {
            apk.openWithDefaultApplication();
            say("Opening the installer for v" + version + "... If Android asks, allow installing apps from\n" +
               "Contraption Launcher, then tap Update.");
         }
         catch(e:Error)
         {
            Log.write("openInstaller: " + e.message);
            say("Downloaded v" + version + ", but couldn't open the installer (" + e.message + ").\n" +
               "Download it from " + Updater.RELEASES_PAGE + " instead.");
         }
      }

      /**
       * The launcher's version as players see it: the descriptor's versionLabel (Android's
       * versionName). versionNumber is separate and only orders updates (Android's versionCode).
       */
      private static function get appVersion() : String
      {
         var d:XML = NativeApplication.nativeApplication.applicationDescriptor;
         var ns:Namespace = d.namespace();
         var label:String = String(d.ns::versionLabel);
         return label ? label : String(d.ns::versionNumber);
      }

      private function addButton(label:String, x:int, y:int, w:int, action:Function) : PillButton
      {
         var b:PillButton = new PillButton(label, w, 44);
         b.x = x;
         b.y = y;
         b.addEventListener(MouseEvent.CLICK, function(e:MouseEvent):void { action(); });
         home.addChild(b);
         return b;
      }

      private function addLabel(text:String, y:int) : void
      {
         var t:TextField = UI.text(text, 14, 0x0E1F55, false, true);
         t.x = 1136 / 2 - 300 - t.width - 12;
         t.y = y + 12;
         home.addChild(t);
      }

      private function makeTile(g:Object) : Sprite
      {
         var ready:Boolean = GameFiles.installed(g.id);
         var t:Sprite = new Sprite();
         t.name = "tile_" + g.id;
         t.buttonMode = true;
         t.mouseChildren = false;
         t.graphics.lineStyle(5, IconButton.INK);
         t.graphics.beginFill(0xFFFFFF, ready ? 1 : 0.75);
         t.graphics.drawRoundRect(0, 0, 300, 320, 44, 44);
         t.graphics.endFill();
         t.filters = [new DropShadowFilter(5, 70, 0x1B2F8F, 0.35, 12, 12)];

         var art:Sprite = new Sprite();
         art.x = 150;
         art.y = 120;
         t.addChild(art);
         if(GameFiles.iconFile(g.id).exists)
         {
            var l:Loader = new Loader();
            l.contentLoaderInfo.addEventListener(Event.COMPLETE, function(e:Event):void
            {
               var b:Bitmap = l.content as Bitmap;
               if(b)
               {
                  b.smoothing = true;
                  b.width = b.height = 150;
                  b.x = b.y = -75;
                  art.addChild(b);
               }
            });
            l.loadBytes(SaveBackup.read(GameFiles.iconFile(g.id)));
         }
         else
         {
            art.addChild(placeholderArt());
         }

         var name:TextField = UI.text(g.title, 22, 0x0E1F55, false, true);
         name.x = (300 - name.width) / 2;
         name.y = 214;
         t.addChild(name);
         var st:TextField = UI.text(ready ? "Tap to play" : "Game files needed", 16, ready ? 0x0A7A00 : 0xB03030, false, true);
         st.x = (300 - st.width) / 2;
         st.y = 256;
         t.addChild(st);
         t.addEventListener(MouseEvent.CLICK, function(e:MouseEvent):void
         {
            if(GameFiles.installed(g.id)) launch(g.id);
            else say(g.title + ": tap Locate game folder and pick your Steam \"Fantastic Contraption Classic\" folder.");
         });
         return t;
      }

      /** Generic wheel-and-rod drawing for a game whose files aren't imported yet. */
      private static function placeholderArt() : Shape
      {
         var s:Shape = new Shape();
         s.graphics.lineStyle(10, 0x9C6B30);
         s.graphics.moveTo(-60, 30);
         s.graphics.lineTo(60, -30);
         s.graphics.lineStyle(6, 0x2450FF);
         s.graphics.beginFill(0x87BDF1);
         s.graphics.drawCircle(-60, 30, 30);
         s.graphics.drawCircle(60, -30, 30);
         s.graphics.endFill();
         return s;
      }

      private function say(msg:String) : void
      {
         if(status == null) return;
         status.text = msg;
         var f:* = status.getTextFormat();
         f.align = TextFormatAlign.CENTER;
         status.setTextFormat(f);
         status.x = (1136 - status.width) / 2;
      }

      private static function get isAndroid() : Boolean
      {
         return Capabilities.version.indexOf("AND") == 0;
      }

      // ------------------------------------------------------------------ import

      private function pickFolder() : void
      {
         var f:File = File.documentsDirectory;
         f.addEventListener(Event.SELECT, function(e:Event):void
         {
            var picked:File = e.target as File;
            working(function():void { importResults(GameFiles.scanFolder(picked), false); });
         });
         withFileAccess(function():void { f.browseForDirectory("Pick the Fantastic Contraption Classic folder"); });
      }

      private function pickZip() : void
      {
         var f:File = new File();
         f.addEventListener(Event.SELECT, function(e:Event):void
         {
            var picked:File = e.target as File;
            working(function():void { importResults(GameFiles.scanZip(SaveBackup.read(picked)), false); });
         });
         withFileAccess(function():void { f.browseForOpen("Pick a zip of the Fantastic Contraption Classic folder", isAndroid ? null : [new FileFilter("Zip archive (*.zip)", "*.zip")]); });
      }

      /**
       * Opens a file/folder picker. AIR on Android refuses the pickers ("Error #3800: Access
       * permission denied") until File.requestPermission() has been granted: on recent Android
       * that is granted straight away (the picker itself grants access to what is picked); on
       * older versions it shows the storage permission prompt. If the picker is still refused,
       * ask again once and retry.
       */
      private function withFileAccess(openPicker:Function, retried:Boolean = false) : void
      {
         var open:Function = function():void
         {
            try
            {
               openPicker();
            }
            catch(err:Error)
            {
               Log.write("picker: " + err.errorID + " " + err.message);
               if(err.errorID == 3800 && !retried) requestAccess(function():void { withFileAccess(openPicker, true); });
               else say("Can't open the file picker: " + err.message);
            }
         };
         if(File.permissionStatus == PermissionStatus.GRANTED) open();
         else requestAccess(open);
      }

      private function requestAccess(then:Function) : void
      {
         var f:File = new File();   // no path: "general file access" (see the AIR SDK release notes)
         f.addEventListener(PermissionEvent.PERMISSION_STATUS, function(e:PermissionEvent):void
         {
            Log.write("file permission: " + e.status);
            if(e.status == PermissionStatus.GRANTED) then();
            else say("File access wasn't allowed. Allow storage access for Contraption Launcher in Android Settings > Apps.");
         });
         try
         {
            f.requestPermission();
         }
         catch(err:Error)
         {
            Log.write("requestPermission: " + err.message);
            then();   // nothing to request on this platform: just try
         }
      }

      /** Shows "Checking files..." for a frame before the (blocking) scan and hash check. */
      private function working(task:Function) : void
      {
         say("Checking files...");
         setTimeout(function():void
         {
            try { task(); }
            catch(err:Error) { Log.write("import: " + err.getStackTrace()); say("Couldn't read those files: " + err.message); }
         }, 60);
      }

      private function importResults(results:Array, acceptUnknown:Boolean) : void
      {
         if(results.length == 0)
         {
            say("No Fantastic Contraption files found there. Pick the \"Fantastic Contraption Classic\" folder\n" +
               "(the one containing contraption1 and contraption2), or a zip of it.");
            return;
         }
         var lines:Array = [];
         var queue:Array = results.concat();
         var next:Function = function():void
         {
            if(queue.length == 0)
            {
               Log.write("import: " + lines.join(" | "));
               buildHome();
               say(lines.join("\n"));
               return;
            }
            var r:Object = queue.shift();
            var unknown:Array = GameFiles.unknownFiles(r);
            if(r.missing.length)
            {
               lines.push(r.game.title + ": missing " + r.missing.join(", ") + " - not imported.");
               next();
            }
            else if(unknown.length && !acceptUnknown)
            {
               ask(r.game.title + ": " + unknown.join(", ") + (unknown.length == 1 ? " doesn't" : " don't") +
                  " match the Steam version this launcher was made for.\nIt may be a different version and might not work. Use it anyway?",
                  function(yes:Boolean):void
                  {
                     if(yes) { GameFiles.install(r); lines.push(r.game.title + ": imported (unrecognised version)." + absentNote(r)); }
                     else lines.push(r.game.title + ": not imported.");
                     next();
                  });
            }
            else
            {
               GameFiles.install(r);
               lines.push(r.game.title + ": ready (" + r.files.length + (r.files.length == 1 ? " file" : " files") + " checked)." + absentNote(r));
               next();
            }
         };
         next();
      }

      /** Says which optional files (music) the game will have to do without. */
      private static function absentNote(r:Object) : String
      {
         var absent:Array = GameFiles.optionalAbsent(r);
         if(absent.length == 0) return "";
         var optional:int = 0;
         for each(var f:Object in r.game.files) if(f.optional) optional++;
         return absent.length == optional ? " No music files found: it will play without music." :
            " " + absent.length + " of " + optional + " music files not found: those tracks won't play.";
      }

      private function ask(question:String, answer:Function, yesLabel:String = "Use it anyway", noLabel:String = "Skip") : void
      {
         dialog = new Sprite();
         dialog.graphics.beginFill(0, 0.45);
         dialog.graphics.drawRect(Screen.left, Screen.top, Screen.right - Screen.left, Screen.bottom - Screen.top);
         dialog.graphics.endFill();
         var box:Sprite = new Sprite();
         box.x = 218;
         box.y = 170;
         box.graphics.lineStyle(5, IconButton.INK);
         box.graphics.beginFill(0xFFFFFF);
         box.graphics.drawRoundRect(0, 0, 700, 280, 40, 40);
         box.graphics.endFill();
         dialog.addChild(box);
         var q:TextField = UI.text(question, 16, 0x222222, false);
         q.wordWrap = true;
         q.autoSize = TextFieldAutoSize.LEFT;
         q.width = 620;
         q.x = 40;
         q.y = 40;
         box.addChild(q);
         var yes:PillButton = new PillButton(yesLabel, 220);
         yes.name = "dialogYes";
         yes.x = 110;
         yes.y = 190;
         box.addChild(yes);
         var no:PillButton = new PillButton(noLabel, 220);
         no.x = 370;
         no.y = 190;
         box.addChild(no);
         var done:Function = function(v:Boolean):void { removeChild(dialog); dialog = null; answer(v); };
         yes.addEventListener(MouseEvent.CLICK, function(e:MouseEvent):void { done(true); });
         no.addEventListener(MouseEvent.CLICK, function(e:MouseEvent):void { done(false); });
         addChild(dialog);
      }

      // ------------------------------------------------------------------ saves

      private function exportSaves() : void
      {
         var zip:ByteArray;
         try
         {
            zip = SaveBackup.exportZip();
         }
         catch(e:Error)
         {
            say("Export failed: " + e.message);
            return;
         }
         var target:File = File.documentsDirectory.resolvePath("FantasticContraption-saves-" + SaveBackup.stamp().substr(0, 10) + ".zip");
         target.addEventListener(Event.SELECT, function(e:Event):void
         {
            var f:File = e.target as File;
            try
            {
               if(!isAndroid && f.extension != "zip") f = new File(f.nativePath + ".zip");
               SaveBackup.write(f, zip);
               say("Saved " + f.name + ": both games' saves, downloaded levels and settings (" + Math.ceil(zip.length / 1024) + " KB).");
            }
            catch(err:Error)
            {
               say("Export failed: " + err.message);
            }
         });
         withFileAccess(function():void { target.browseForSave("Export Fantastic Contraption saves"); });
      }

      private function importSaves() : void
      {
         var f:File = new File();
         f.addEventListener(Event.SELECT, function(e:Event):void
         {
            var picked:File = e.target as File;
            try { restoreSaves(SaveBackup.read(picked), picked.name); }
            catch(err:Error) { say("Can't read that file: " + err.message); }
         });
         withFileAccess(function():void { f.browseForOpen("Import Fantastic Contraption saves", isAndroid ? null : [new FileFilter("Zip archive (*.zip)", "*.zip")]); });
      }

      /** Asks, then replaces the saves of the game(s) in the backup (both, for a launcher export). */
      public function restoreSaves(bytes:ByteArray, what:String, confirmed:Boolean = false) : void
      {
         var games:String;
         try
         {
            games = SaveBackup.gamesIn(SaveBackup.inspect(bytes)).map(function(g:String, ...a):String {
               return g == "fc1" ? "Fantastic Contraption" : "Fantastic Contraption 2"; }).join(" and ");
         }
         catch(e:Error)
         {
            say("Can't import: " + e.message);
            return;
         }
         var question:String = "Replace the " + games + " saves on this device with " + what + "?\n" +
            "Your current saves are kept, so you can undo this.";
         if(gamePlayed)
         {
            // A game ran in this session and may still hold its saves in memory.
            ask(question + "\nThe app needs to close to finish; open it again afterwards.", function(yes:Boolean):void
            {
               if(!yes) return;
               SaveBackup.stageImport(bytes);
               NativeApplication.nativeApplication.exit(0);
            }, "Replace and close", "Cancel");
            return;
         }
         var apply:Function = function(yes:Boolean):void
         {
            if(!yes) return;
            var msg:String = SaveBackup.applyImport(bytes);
            buildHome();
            say(msg);
         };
         if(confirmed) apply(true);
         else ask(question, apply, "Replace saves", "Cancel");
      }

      // ------------------------------------------------------------------ launch

      /** The game's Quit button: it has shut itself down; show the home screen again. */
      private function onGameQuit() : void
      {
         if(gameLoader)
         {
            if(gameLoader.parent) removeChild(gameLoader);
            try { gameLoader.unloadAndStop(true); } catch(e:Error) {}
            gameLoader = null;
         }
         addChild(home);
         buildHome();
         // Test: --after-quit <game> <outDir> <scenario>
         var i:int = args.indexOf("--after-quit");
         if(i >= 0 && args.length > i + 3)
         {
            var next:String = args[i + 1], out:String = args[i + 2], scen:String = args[i + 3];
            args = ["--selftest", out, scen];
            setTimeout(function():void
            {
               var bd:BitmapData = new BitmapData(stage.stageWidth, stage.stageHeight, false, 0);
               bd.draw(stage);
               new File(out).createDirectory();
               SaveBackup.write(new File(out).resolvePath("00-home-after-quit.png"), bd.encode(bd.rect, new PNGEncoderOptions()));
               launch(next);
            }, 1500);
         }
      }

      private function launch(id:String) : void
      {
         if(!GameFiles.installed(id))
         {
            say("Game files needed first.");
            return;
         }
         say("Starting...");
         var loader:Loader = new Loader();
         gameLoader = loader;
         // A fresh child domain per game (FC1 and FC2 define the same class names). It must be a
         // child of this domain, not a parentless one: in a parentless domain, code loaded with
         // loadBytes can't Font.registerFont (FC1 does at startup).
         var ctx:LoaderContext = new LoaderContext(false, new ApplicationDomain(ApplicationDomain.currentDomain));
         loader.contentLoaderInfo.addEventListener(Event.COMPLETE, function(e:Event):void
         {
            removeChild(home);
            addChild(loader);
            gamePlayed = true;
            Object(loader.content).start(args, importMessage, onGameQuit);
            importMessage = null;
         });
         loader.contentLoaderInfo.addEventListener(IOErrorEvent.IO_ERROR, function(e:IOErrorEvent):void
         {
            say("Couldn't start the game: " + e.text);
         });
         loader.load(new URLRequest("app:/" + SHELLS[id]), ctx);
      }
   }
}
