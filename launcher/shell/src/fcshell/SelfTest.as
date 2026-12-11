package fcshell
{
   import flash.desktop.NativeApplication;
   import flash.display.BitmapData;
   import flash.display.DisplayObject;
   import flash.display.DisplayObjectContainer;
   import flash.display.MovieClip;
   import flash.display.PNGEncoderOptions;
   import flash.display.Stage;
   import flash.events.Event;
   import flash.events.KeyboardEvent;
   import flash.events.MouseEvent;
   import flash.events.TouchEvent;
   import flash.filesystem.File;
   import flash.filesystem.FileMode;
   import flash.filesystem.FileStream;
   import flash.geom.Point;
   import flash.geom.Rectangle;
   import flash.media.SoundMixer;
   import flash.system.ApplicationDomain;
   import flash.text.TextField;
   import flash.utils.ByteArray;
   import flash.utils.getQualifiedClassName;
   import flash.utils.setTimeout;

   /**
    * Desktop test harness:  adl app.xml <dir> -- --selftest <outDir> [scenario]
    * Scenarios are lists of [delayMs, fn]; notes go to <outDir>/result.txt, screenshots to PNGs.
    */
   public class SelfTest
   {
      private var stage:Stage;
      private var out:File;
      private var log:Array = [];

      public function SelfTest(stage:Stage, outDir:String, scenario:String)
      {
         this.stage = stage;
         out = new File(outDir);
         out.createDirectory();
         var s:Array = this["scenario_" + (scenario || "gestures")]();
         s.push([300, finish]);
         steps(s);
      }

      // ------------------------------------------------------------- scenarios

      private function boot() : Array
      {
         return [
            [3000, function():void { note("game on stage: " + (GameHost.game && GameHost.game.stage != null)); }],
            [300,  function():void { stage.dispatchEvent(new KeyboardEvent(KeyboardEvent.KEY_DOWN, true, false, 32, 32)); }],
            [2500, function():void { }]
         ];
      }

      public function scenario_gestures() : Array
      {
         return boot().concat([
            [10,   function():void { shot("02-menu"); Object(GameHost.game).loadLevel(1000); }],
            [8000, function():void { shot("03-level"); note("arena: " + canvasInfo()); }],
            [200,  function():void { tapTest(); }],
            [500,  function():void { touch(TouchEvent.TOUCH_BEGIN, 1, 468, 320); mouse(GameHost.game, MouseEvent.MOUSE_DOWN, 468, 320); touch(TouchEvent.TOUCH_BEGIN, 2, 668, 320); }],
            [50,   function():void { for(var k:int = 1; k <= 10; k++) { touch(TouchEvent.TOUCH_MOVE, 1, 468 - k * 10, 320); touch(TouchEvent.TOUCH_MOVE, 2, 668 + k * 10, 320); } note("after pinch: " + canvasInfo()); }],
            [100,  function():void { for(var k:int = 1; k <= 10; k++) { touch(TouchEvent.TOUCH_MOVE, 1, 368 + k * 10, 320 + k * 6); touch(TouchEvent.TOUCH_MOVE, 2, 768 + k * 10, 320 + k * 6); } note("after pan: " + canvasInfo()); }],
            [100,  function():void { touch(TouchEvent.TOUCH_END, 1, 468, 380); touch(TouchEvent.TOUCH_END, 2, 868, 380); mouse(GameHost.game, MouseEvent.MOUSE_UP, 468, 380); }],
            [1500, function():void { shot("04-after-gesture"); note("1.5s later (game must not undo it): " + canvasInfo()); }],
            [100,  function():void { touch(TouchEvent.TOUCH_BEGIN, 3, 268, 320); touch(TouchEvent.TOUCH_BEGIN, 4, 868, 320); for(var k:int = 1; k <= 25; k++) { touch(TouchEvent.TOUCH_MOVE, 3, 268 + k * 11, 320); touch(TouchEvent.TOUCH_MOVE, 4, 868 - k * 11, 320); } touch(TouchEvent.TOUCH_END, 3, 543, 320); touch(TouchEvent.TOUCH_END, 4, 593, 320); }],
            [1500, function():void { shot("05-zoomed-out"); note("zoomed out: " + canvasInfo()); }]
         ]);
      }

      /** Wide screens (test.sh with TEST_W=1422): menu, a level, the level zoomed out. */
      public function scenario_wide() : Array
      {
         var fc1:Boolean = ShellBase.profile.id == "fc1";
         return boot().concat([
            [1500, function():void { shot("w1-menu"); if(fc1) Object(GameHost.game).loadLevel(1000); else fc2OpenLevel(2); }],
            [7000, function():void { shot("w2-level"); note("arena: " + canvasInfo()); note(hudInfo()); }],
            [100,  function():void { touch(TouchEvent.TOUCH_BEGIN, 3, 268, 320); touch(TouchEvent.TOUCH_BEGIN, 4, 868, 320); for(var k:int = 1; k <= 25; k++) { touch(TouchEvent.TOUCH_MOVE, 3, 268 + k * 11, 320); touch(TouchEvent.TOUCH_MOVE, 4, 868 - k * 11, 320); } touch(TouchEvent.TOUCH_END, 3, 543, 320); touch(TouchEvent.TOUCH_END, 4, 593, 320); }],
            [1500, function():void { shot("w3-zoomed-out"); note("zoomed out: " + canvasInfo()); Settings.fullScreen = false; }],
            [500,  function():void { shot("w4-full-screen-off"); note("full screen off: game x=" + GameHost.game.x + " clip=" + GameHost.game.scrollRect + " gear x=" + byName("fcshellGear").x); press(byName("fcshellGear")); }],
            [800,  function():void { shot("w5-settings"); Object(find("SettingsMenu")).close(); Settings.fullScreen = true; }],
            [500,  function():void { shot("w6-full-screen-on"); note("full screen on: game x=" + GameHost.game.x + " clip=" + GameHost.game.scrollRect + " gear x=" + byName("fcshellGear").x); Settings.reset(); }]
         ]);
      }

      /**
       * Undo with a jointed contraption (wheel + rods), waiting as long as a player would:
       * redo must stay available after an undo.
       */
      public function scenario_undojoints() : Array
      {
         var fc1:Boolean = ShellBase.profile.id == "fc1";
         var arena:Function = function():Object { return GameHost.activeArena; };
         var u:Function = function():Object { return ShellBase.undo; };
         var state:Function = function():String { return "parts=" + arena().getLevelXml().playerBlocks.children().length() + " history=" + u().size + " canUndo=" + u().canUndo + " canRedo=" + u().canRedo; };
         var load:Function = function(xml:XML):void { if(fc1) arena().loadFromXml(xml); else arena().loadFromXml(xml, false); };
         var build:Function = function(n:int):void {
            var xml:XML = arena().getLevelXml().copy();
            var sx:Number = Number(xml.start.position.x), sy:Number = Number(xml.start.position.y);
            var pb:XML = xml.playerBlocks[0];
            var base:int = pb.children().length();
            note("existing player blocks: " + pb.toXMLString().substr(0, 300));
            // a wheel, then n rods each jointed to the wheel's centre
            pb.appendChild(new XML("<ClockwiseWheel id='" + base + "'><rotation>0</rotation><position><x>" + sx + "</x><y>" + sy + "</y></position><width>40</width><height>40</height><goalBlock>false</goalBlock><joints/></ClockwiseWheel>"));
            for(var k:int = 1; k <= n; k++)
               pb.appendChild(new XML("<SolidRod id='" + (base + k) + "'><rotation>" + (k * 0.7) + "</rotation><position><x>" + (sx + 30 * Math.cos(k * 0.7)) + "</x><y>" + (sy + 30 * Math.sin(k * 0.7)) + "</y></position><width>60</width><height>8</height><goalBlock>false</goalBlock><joints><jointedTo>" + base + "</jointedTo></joints></SolidRod>"));
            load(xml);
         };
         var level:Function = function():void { if(fc1) Object(GameHost.game).loadLevel(1000); else fc2OpenLevel(1); };
         var key:Function = function(code:int):void { stage.dispatchEvent(new KeyboardEvent(KeyboardEvent.KEY_DOWN, true, false, code, code)); stage.dispatchEvent(new KeyboardEvent(KeyboardEvent.KEY_UP, true, false, code, code)); };
         return boot().concat([
            [10,   function():void { level(); }],
            [7000, function():void { note("loaded: " + state()); build(1); }],
            [1500, function():void { note("built wheel + 1 rod: " + state()); note("xml: " + arena().getLevelXml().playerBlocks.toXMLString().replace(/\s+/g, " ").substr(0, 900)); build(1); }],
            [1500, function():void { note("built more: " + state()); press(byName("fcshellUndo")); }],
            [100,  function():void { note("UNDO +0.1s: " + state()); }],
            [1500, function():void { note("UNDO +1.6s: " + state() + " (want canRedo=true)"); press(byName("fcshellRedo")); }],
            [1500, function():void { note("REDO +1.5s: " + state()); key(32); }],
            [2500, function():void { note("running: " + arena().isRunning()); key(32); }],
            [1500, function():void { note("stopped: running=" + arena().isRunning() + " " + state()); press(byName("fcshellUndo")); }],
            [1500, function():void { note("UNDO 1 after run +1.5s: " + state()); press(byName("fcshellUndo")); }],
            [1500, function():void { note("UNDO 2 after run +1.5s: " + state() + " (want canRedo=true, parts=1)"); }]
         ]);
      }

      /** Undo around a successful run: win a level (goal piece placed in the goal), then Back, Stop, undo. */
      public function scenario_undowin() : Array
      {
         var fc1:Boolean = ShellBase.profile.id == "fc1";
         var arena:Function = function():Object { return GameHost.activeArena; };
         var u:Function = function():Object { return ShellBase.undo; };
         var undoBtn:Function = function():DisplayObject { return byName("fcshellUndo"); };
         var state:Function = function():String {
            var a:Object = arena();
            return (a ? "parts=" + a.getLevelXml().playerBlocks.children().length() + " running=" + a.isRunning() : "no active arena") +
               " history=" + u().size + " canUndo=" + u().canUndo + " canRedo=" + u().canRedo + " undo visible=" + undoBtn().visible + " alpha=" + undoBtn().alpha.toFixed(2);
         };
         var key:Function = function(code:int):void { stage.dispatchEvent(new KeyboardEvent(KeyboardEvent.KEY_DOWN, true, false, code, code)); stage.dispatchEvent(new KeyboardEvent(KeyboardEvent.KEY_UP, true, false, code, code)); };
         var load:Function = function(xml:XML):void { if(fc1) arena().loadFromXml(xml); else arena().loadFromXml(xml, false); };
         var level:Function = function():void { if(fc1) Object(GameHost.game).loadLevel(1000); else fc2OpenLevel(1); };
         var ui:Function = function():String { return findAll("Button").concat(findAll("SimpleButton")).map(function(b:*, ...r):String { return getQualifiedClassName(b).split("::").pop(); }).join(","); };
         return boot().concat([
            [10,   function():void { level(); }],
            [7000, function():void {
               note("loaded: " + state());
               var xml:XML = arena().getLevelXml().copy();
               note("level xml: " + xml.toXMLString().replace(/\s+/g, " ").substr(0, 1200));
               // a rod in the build area (history entry), and every goal piece moved into the goal
               var sx:Number = Number(xml.start.position.x), sy:Number = Number(xml.start.position.y);
               xml.playerBlocks[0].appendChild(new XML("<SolidRod><rotation>0</rotation><position><x>" + sx + "</x><y>" + sy + "</y></position><width>60</width><height>8</height><goalBlock>false</goalBlock><joints/></SolidRod>"));
               load(xml);
            }],
            [1500, function():void {
               var xml:XML = arena().getLevelXml().copy();
               for each(var g:XML in xml.playerBlocks.*.(goalBlock == "true")) { g.position.x = xml.end.position.x; g.position.y = xml.end.position.y; }
               load(xml);
            }],
            [1500, function():void { note("built: " + state()); key(32); }],
            [4000, function():void { note("after run (won?): " + state() + " | buttons: " + ui()); shot("u1-won"); }],
            [10,   function():void { var b:DisplayObject = find("SmallBackButton"); note("back button: " + (b != null)); if(b) press(b); }],
            [1500, function():void { note("after Back: " + state()); shot("u2-back"); key(32); }],
            [1500, function():void { note("after Stop: " + state()); press(undoBtn()); }],
            [1500, function():void { note("after undo: " + state()); shot("u3-undo"); }]
         ]);
      }

      /** Opens Player Levels and dumps the geometry of each row's buttons. */
      public function scenario_explore() : Array
      {
         return boot().concat([
            [10,   function():void { press(find("UserGenLevelsButton")); }],
            [7000, function():void {
               shot("10-player-levels");
               for each(var b:DisplayObject in findAll("PlayLevelSmallButton"))
               {
                  var r:Rectangle = b.getBounds(stage);
                  var row:DisplayObject = b.parent;
                  note("play levelId=" + Object(b).levelId + " bounds=" + r + " rowBg=" + row.getBounds(stage) + " rowBgClass=" + getQualifiedClassName(row));
               }
               for each(var n:String in ["SolutionsButton", "LinkLevelButton"])
               {
                  var o:DisplayObject = find(n);
                  if(o) note(n + " bounds=" + o.getBounds(stage));
               }
            }]
         ]);
      }

      // ------------------------------------------------------------------ FC2

      /** Opens FC2 official level n the way the main menu does (MenuEvent "loadOfficialLevel"). */
      private function fc2OpenLevel(n:int) : void
      {
         var me:Class = GameHost.domain.getDefinition("contraption.menu.MenuEvent") as Class;
         var e:Object = new me("loadOfficialLevel", true, true);
         e.levelNumber = n;
         find("MainMenu").dispatchEvent(e as Event);
      }

      private function describe(o:DisplayObjectContainer) : String
      {
         var out:Array = [];
         for(var i:int = 0; i < o.numChildren; i++)
         {
            var c:DisplayObject = o.getChildAt(i);
            out.push(getQualifiedClassName(c).split("::").pop() + (c.name && c.name.indexOf("instance") != 0 ? "(" + c.name + ")" : "") + "@" + c.getBounds(stage).toString().replace(/[()]/g, ""));
         }
         return out.join("\n   ");
      }

      /** FC2: main menu layout, a level, gestures, music, background audio. */
      public function scenario_fc2() : Array
      {
         return boot().concat([
            [10,   function():void { GameHost.staticOf("contraption.Configuration", "getInstance")().setMute(false); }],
            [1500, function():void {
               shot("40-fc2-menu");
               note("fonts: " + flash.text.Font.enumerateFonts(false).map(function(f:*, ...a):String { return f.fontName + "/" + f.fontStyle + "/" + f.fontType + "/" + flash.utils.getQualifiedClassName(f); }).join(", "));
               var mm:DisplayObjectContainer = find("MainMenu") as DisplayObjectContainer;
               note("MainMenu at " + mm.x + "," + mm.y + " scale " + mm.scaleX + "; game root scale " + GameHost.game.scaleX + "\n   " + describe(mm));
               note("music (menu): " + (ShellBase.music ? ShellBase.music.nowPlaying + " | " + ShellBase.music.debugState : "no player"));
            }],
            [800,  function():void { fc2OpenLevel(1); }],
            [2000, function():void { note("music (level 1): " + ShellBase.music.nowPlaying); Object(GameHost.game).loadMainMenu(); }],
            [3000, function():void { note("music (back in menu): " + ShellBase.music.nowPlaying); GameHost.staticOf("contraption.Configuration", "getInstance")().setMute(true); }],
            [1000, function():void { note("music (muted): " + ShellBase.music.nowPlaying); GameHost.staticOf("contraption.Configuration", "getInstance")().setMute(false); fc2OpenLevel(2); }],
            [6000, function():void { shot("42-fc2-level"); note("arena: " + canvasInfo() + "; music (level): " + (ShellBase.music ? ShellBase.music.nowPlaying : "-")); tapTest(); }],
            [500,  function():void { touch(TouchEvent.TOUCH_BEGIN, 1, 468, 320); mouse(GameHost.game, MouseEvent.MOUSE_DOWN, 468, 320); touch(TouchEvent.TOUCH_BEGIN, 2, 668, 320); }],
            [50,   function():void { for(var k:int = 1; k <= 10; k++) { touch(TouchEvent.TOUCH_MOVE, 1, 468 - k * 10, 320); touch(TouchEvent.TOUCH_MOVE, 2, 668 + k * 10, 320); } note("after pinch: " + canvasInfo()); }],
            [100,  function():void { for(var k:int = 1; k <= 10; k++) { touch(TouchEvent.TOUCH_MOVE, 1, 368 + k * 10, 320 + k * 6); touch(TouchEvent.TOUCH_MOVE, 2, 768 + k * 10, 320 + k * 6); } note("after pan: " + canvasInfo()); }],
            [100,  function():void { touch(TouchEvent.TOUCH_END, 1, 468, 380); touch(TouchEvent.TOUCH_END, 2, 868, 380); mouse(GameHost.game, MouseEvent.MOUSE_UP, 468, 380); }],
            [1500, function():void { shot("43-fc2-after-gesture"); note("1.5s later (game must not undo it): " + canvasInfo()); }],
            [100,  function():void { touch(TouchEvent.TOUCH_BEGIN, 3, 268, 320); touch(TouchEvent.TOUCH_BEGIN, 4, 868, 320); for(var k:int = 1; k <= 25; k++) { touch(TouchEvent.TOUCH_MOVE, 3, 268 + k * 11, 320); touch(TouchEvent.TOUCH_MOVE, 4, 868 - k * 11, 320); } touch(TouchEvent.TOUCH_END, 3, 543, 320); touch(TouchEvent.TOUCH_END, 4, 593, 320); }],
            [1500, function():void { shot("44-fc2-zoomed-out"); note("zoomed out: " + canvasInfo()); }],
            [10,   function():void {
               NativeApplication.nativeApplication.dispatchEvent(new Event(Event.DEACTIVATE));
               note("volume in background: " + SoundMixer.soundTransform.volume);
               NativeApplication.nativeApplication.dispatchEvent(new Event(Event.ACTIVATE));
               note("volume back in front: " + SoundMixer.soundTransform.volume);
            }]
         ]);
      }

      /** FC2: settings, toolbar size, top-right buttons, zoom bubble, undo/redo. */
      public function scenario_fc2addons() : Array
      {
         var arena:Function = function():Object { return GameHost.activeArena; };
         var parts:Function = function():int { return arena().getLevelXml().playerBlocks.children().length(); };
         var dash:Function = function():DisplayObject { return find("DashboardImpl"); };
         var tool:Function = function():String {
            for each(var t:Object in findAll("TextField", dash() as DisplayObjectContainer))
               if(t.text && t.text.indexOf("(") > 0) return t.text.split(":")[0];
            return "?";
         };
         var u:Function = function():Object { return ShellBase.undo; };
         var state:Function = function():String { return "parts=" + parts() + " history=" + u().size + " canUndo=" + u().canUndo + " canRedo=" + u().canRedo + " tool='" + tool() + "'"; };
         /** "Builds" a part: loads the level with a copy of its first player part, shifted. */
         var addPart:Function = function(dx:Number):void {
            var xml:XML = arena().getLevelXml().copy();
            var c:XML = xml.playerBlocks.children()[0].copy();
            c.position.x = Number(c.position.x) + dx;
            xml.playerBlocks.appendChild(c);
            arena().loadFromXml(xml, false);
         };
         var bubble:Function = function():DisplayObject { return find("Magnifier"); };
         return boot().concat([
            [500,  function():void { shot("90-fc2-menu"); press(byName("fcshellSettingsMenuButton")); }],
            [800,  function():void { shot("91-fc2-settings"); Settings.snap = 2; Settings.uiScale = 1.3; Settings.bubble = 2; Object(find("SettingsMenu")).close(); fc2OpenLevel(1); }],
            [6000, function():void { shot("92-fc2-level"); note("dashboard scale=" + dash().scaleX + " undo visible=" + byName("fcshellUndo").visible + " gear visible=" + byName("fcshellGear").visible + " gear y=" + byName("fcshellGear").y); }],
            // zoom bubble
            [10,   function():void { mouse(dash() as DisplayObject, MouseEvent.MOUSE_DOWN, 5, 5); }],
            [300,  function():void { note("bubble on toolbar press: " + bubble().visible + " (want false)"); mouse(dash() as DisplayObject, MouseEvent.MOUSE_UP, 5, 5); mouse(GameHost.game, MouseEvent.MOUSE_DOWN, zone().x, zone().y); }],
            [300,  function():void { note("bubble on level press: " + bubble().visible + " (want true)"); mouse(GameHost.game, MouseEvent.MOUSE_UP, zone().x, zone().y); }],
            [300,  function():void { note("bubble after quick tap: " + bubble().visible + " (want false)"); }],
            // undo / redo
            [500,  function():void { note("start: " + state()); dash().dispatchEvent(new Event("hollowRod")); note("tool -> " + tool()); addPart(-60); }],
            [800,  function():void { note("after part 1: " + state()); addPart(60); }],
            [800,  function():void { note("after part 2: " + state()); dash().dispatchEvent(new Event("cwWheel")); }],
            [800,  function():void { note("tool change only: " + state()); press(byName("fcshellUndo")); }],
            [800,  function():void { note("UNDO -> " + state()); press(byName("fcshellUndo")); }],
            [800,  function():void { note("UNDO -> " + state()); press(byName("fcshellRedo")); }],
            [800,  function():void { note("REDO -> " + state()); dash().dispatchEvent(new Event("go")); }],
            [800,  function():void { var b:int = parts(); press(byName("fcshellUndo")); note("running=" + arena().isRunning() + " undo alpha=" + byName("fcshellUndo").alpha.toFixed(2) + " parts " + b + " -> " + parts()); dash().dispatchEvent(new Event("stop")); }],
            [1200, function():void { note("stopped: " + state()); shot("93-fc2-after"); Settings.reset(); }]
         ]);
      }

      /** FC2 backup run 1: change a setting, export, revert it, stage the export. */
      public function scenario_fc2backupwrite() : Array
      {
         return boot().concat([
            [10, function():void {
               var cfg:Object = GameHost.staticOf("contraption.Configuration", "getInstance")();
               cfg.setMute(true);
               var zip:ByteArray = SaveBackup.exportZip();
               write("export.zip", zip);
               note("exported: " + Zip.read(zip).map(function(e:*, ...a):String { return e.name; }).join(", "));
               cfg.setMute(false);
               note("muted after revert: " + cfg.isMuted() + "; staged " + SaveBackup.stageImport(zip));
            }]
         ]);
      }

      /** FC2 backup run 2: the setting must be back. */
      public function scenario_fc2backupread() : Array
      {
         return boot().concat([
            [10, function():void { note("muted after import: " + GameHost.staticOf("contraption.Configuration", "getInstance")().isMuted() + "; undo backup: " + (SaveBackup.latestAutoBackup != null)); }]
         ]);
      }

      // ------------------------------------------------------------------ settings (FC1)

      public function scenario_settingsui() : Array
      {
         return boot().concat([
            [300,  function():void { shot("50-menu"); press(byName("fcshellSettingsMenuButton")); }],
            [800,  function():void { shot("51-settings-default"); }],
            [10,   function():void { Settings.snap = 2; Settings.uiScale = 1.3; Settings.bubble = 2; Object(find("SettingsMenu")).close(); press(byName("fcshellSettingsMenuButton")); }],
            [800,  function():void { shot("52-settings-changed"); Object(find("SettingsMenu")).close(); Object(GameHost.game).loadLevel(1000); }],
            [7000, function():void { shot("53-level-toolbar-130"); note("gear visible: " + byName("fcshellGear").visible + "; dashboard scale: " + find("DashboardImpl").scaleX); press(byName("fcshellGear")); }],
            [800,  function():void { shot("54-settings-in-level"); note("arena blocked while panel open: " + (GameHost.activeArena == null)); Settings.reset(); }]
         ]);
      }

      /** Zoom bubble: not on the toolbar, closes after a quick tap, resizes. */
      public function scenario_bubble() : Array
      {
         var bubble:Function = function():DisplayObject { return find("Magnifier"); };
         var dashButton:Function = function():DisplayObject {
            var all:Array = findAll("DashboardButton", find("DashboardImpl") as DisplayObjectContainer);
            return all.length ? all[0] : (find("DashboardImpl") as DisplayObjectContainer).getChildAt(0);
         };
         return boot().concat([
            [10,   function():void { Settings.bubble = 1.5; Settings.bubbleSize = 1; Object(GameHost.game).loadLevel(1000); }],
            [7000, function():void { var b:DisplayObject = dashButton(); note("toolbar target: " + getQualifiedClassName(b)); mouse(b, MouseEvent.MOUSE_DOWN, 5, 5); }],
            [300,  function():void { note("press on toolbar -> bubble visible: " + bubble().visible + " (want false)"); mouse(dashButton(), MouseEvent.MOUSE_UP, 5, 5); }],
            [300,  function():void { note("after toolbar release -> visible: " + bubble().visible + " (want false)"); mouse(GameHost.game, MouseEvent.MOUSE_DOWN, zone().x, zone().y); }],
            [300,  function():void { note("press on level -> visible: " + bubble().visible + " (want true)"); mouse(GameHost.game, MouseEvent.MOUSE_UP, zone().x, zone().y); }],
            [300,  function():void { note("quick tap released (press replayed to game) -> visible: " + bubble().visible + " (want false)"); mouse(GameHost.game, MouseEvent.MOUSE_DOWN, away().x, away().y); }],
            [300,  function():void { note("press far from the build area -> visible: " + bubble().visible + " (want false)"); mouse(GameHost.game, MouseEvent.MOUSE_UP, away().x, away().y); }],
            [10,   function():void { Settings.bubbleSize = 2; mouse(GameHost.game, MouseEvent.MOUSE_DOWN, zone().x, zone().y); }],
            [400,  function():void { note("size 200% -> bubble width " + Math.round(bubble().width) + " (100% is ~150)"); shot("70-bubble-200"); mouse(GameHost.game, MouseEvent.MOUSE_UP, zone().x, zone().y); }],
            [300,  function():void { note("after release -> visible: " + bubble().visible + " (want false)"); press(byName("fcshellGear")); }],
            [800,  function():void { shot("71-settings-4-rows"); Settings.reset(); }]
         ]);
      }

      /** Undo/redo: restores parts, keeps the selected tool, redo cleared by a new change, off while running. */
      public function scenario_undo() : Array
      {
         var arena:Function = function():Object { return GameHost.activeArena; };
         var parts:Function = function():int { return arena().getLevelXml().playerBlocks.children().length(); };
         var tool:Function = function():String {
            for each(var t:Object in findAll("TextField", find("DashboardImpl") as DisplayObjectContainer))
               if(t.text && t.text.indexOf("(") > 0) return t.text.split(":")[0];
            return "?";
         };
         var key:Function = function(code:int):void { stage.dispatchEvent(new KeyboardEvent(KeyboardEvent.KEY_DOWN, true, false, code, code)); stage.dispatchEvent(new KeyboardEvent(KeyboardEvent.KEY_UP, true, false, code, code)); };
         var u:Function = function():Object { return ShellBase.undo; };
         var state:Function = function():String { return "parts=" + parts() + " history=" + u().size + " canUndo=" + u().canUndo + " canRedo=" + u().canRedo + " tool='" + tool() + "'"; };
         /** "Builds" a rod by loading the level with one more SolidRod in the start zone. */
         var addRod:Function = function(dx:Number):void {
            var xml:XML = arena().getLevelXml().copy();
            var sx:Number = Number(xml.start.position.x) + dx, sy:Number = Number(xml.start.position.y);
            xml.playerBlocks.appendChild(new XML("<SolidRod><rotation>0</rotation><position><x>" + sx + "</x><y>" + sy + "</y></position><width>60</width><height>8</height><goalBlock>false</goalBlock><joints/></SolidRod>"));
            arena().loadFromXml(xml);
         };
         return boot().concat([
            [10,   function():void { Object(GameHost.game).loadLevel(1000); }],
            [7000, function():void { note("loaded: " + state()); key(82); note("pressed R: tool now '" + tool() + "'"); addRod(-40); }],
            [800,  function():void { note("after building rod 1: " + state()); addRod(40); }],
            [800,  function():void { note("after building rod 2: " + state()); key(87); note("pressed W (tool change only): " + state()); }],
            [800,  function():void { note("tool change made no history entry: " + state()); shot("80-undo-buttons"); press(byName("fcshellUndo")); }],
            [800,  function():void { note("UNDO -> " + state()); press(byName("fcshellUndo")); }],
            [800,  function():void { note("UNDO -> " + state()); press(byName("fcshellUndo")); }],
            [800,  function():void { note("UNDO at start (no-op) -> " + state()); press(byName("fcshellRedo")); }],
            [800,  function():void { note("REDO -> " + state()); addRod(0); }],
            [800,  function():void { note("new change after undo clears redo -> " + state()); key(32); }],
            [800,  function():void { note("running: undo alpha=" + byName("fcshellUndo").alpha + " running=" + arena().isRunning()); var before:int = parts(); press(byName("fcshellUndo")); note("undo while running ignored: parts " + before + " -> " + parts()); key(32); }],
            [1200, function():void { note("stopped (play/stop adds no entry): " + state()); shot("81-after"); }]
         ]);
      }

      public function scenario_snap1() : Array { return snapTest(1); }
      public function scenario_snap2() : Array { return snapTest(2); }

      /** Rods built with the real mouse by launcher/test-drive.ps1 (see there). */
      private function snapTest(k:Number) : Array
      {
         var waitFor:Function = function(name:String, then:Function, tries:int = 150):void
         {
            var f:File = out.resolvePath(name);
            if(f.exists || tries <= 0) then(f.exists);
            else setTimeout(function():void { waitFor(name, then, tries - 1); }, 200);
         };
         return boot().concat([
            [10,   function():void { Settings.snap = k; Settings.bubble = 2; Settings.uiScale = 1; Object(GameHost.game).loadLevel(1000); }],
            [7000, function():void {
               // Bring the start zone into clear view, below the toolbar.
               var z:Rectangle = find("StartZone").getBounds(stage);
               new ArenaView(stage, GameHost.activeArena).move(new Point(z.x + z.width / 2, z.y + z.height / 2), new Point(568, 400), 1);
            }],
            [500, function():void {
               var sz:Rectangle = find("StartZone").getBounds(stage);
               note("snap=" + k + " start zone (stage) " + sz + " zoom " + canvasInfo());
               var ax:Number = sz.x + sz.width * 0.25, ay:Number = sz.y + sz.height * 0.5;
               var bx:Number = sz.x + sz.width * 0.5, by:Number = ay;
               // Rod 2 starts 14 stage px right of rod 1's end: outside the game's 10, inside 2x.
               var plan:String = [ax, ay, bx, by, bx + 14, by, bx + 14, sz.y + sz.height * 0.85].map(function(v:*, ...a):String { return Math.round(v).toString(); }).join(" ");
               write("ready.txt", plan);
               note("plan (stage px): " + plan);
               waitFor("mid.txt", function(ok:Boolean):void { shot("60-bubble-snap" + k); write("mid-ack.txt", "1"); });
            }],
            [12000, function():void {
               waitFor("done.txt", function(ok:Boolean):void {
                  var xml:XML = Object(GameHost.game).player.getLevelXml();
                  var rods:XMLList = xml.playerBlocks.children();
                  var joints:int = 0;
                  for each(var r:XML in rods) { joints += r.joints.jointedTo.length(); note("   part " + r.localName() + " jointedTo=" + r.joints.jointedTo.length() + " " + r.toXMLString().replace(/\s+/g, " ").substr(0, 160)); }
                  note("driver finished=" + ok + "; player parts=" + rods.length() + "; jointedTo links=" + joints + " -> " + (joints > 0 ? "CONNECTED" : "not connected"));
                  shot("61-result-snap" + k);
               });
            }],
            [3000, function():void { Settings.reset(); }]
         ]);
      }

      private function describeMusic(m:Object) : String
      {
         var out:Array = [];
         for each(var n:String in ["menuSound", "arenaSound0", "arenaSound1", "arenaSound2", "arenaSound3", "arenaSound4"])
         {
            try
            {
               var s:Object = m[n];
               out.push(n + "=" + (s ? s.bytesLoaded + "/" + s.bytesTotal + "B" : "null"));
            }
            catch(e:Error)
            {
               out.push(n + "=(not public)");
            }
         }
         return out.join(", ");
      }

      private var keepRunning:Boolean;

      /** Opens a level, then presses Quit (the launcher continues; see --after-quit). */
      public function scenario_quit() : Array
      {
         keepRunning = true;
         return boot().concat([
            [10,   function():void { shot("95-menu-with-quit"); }],
            [10,   function():void {
               if(GameHost.profile.id == "fc1") Object(GameHost.game).loadLevel(1000); else fc2OpenLevel(1);
            }],
            [6000, function():void {
               note("in level: " + canvasInfo());
               var me:Class = GameHost.domain.getDefinition("contraption.menu.MenuEvent") as Class;
               GameHost.activeArena.dispatchEvent(new me("menuBack", true, true));   // the level's own Back
            }],
            [3000, function():void { shot("96-back-in-menu"); note("quit button visible: " + (byName("fcshellQuitButton") != null)); press(byName("fcshellQuitButton")); }],
            [10,   function():void { note("quit: game root still on stage=" + (GameHost.game != null && GameHost.game.stage != null)); }]
         ]);
      }

      /** Makes game code write its default-path "user" SharedObject, to see where it lands. */
      public function scenario_probe() : Array
      {
         return boot().concat([
            [10, function():void {
               var u:Object = GameHost.staticOf("contraption.User", "getInstance")();
               u.logOut();
               note("game loaderInfo.url=" + GameHost.game.loaderInfo.url);
            }]
         ]);
      }

      private var gameLevelsBefore:String;

      private function gameLevelList() : String
      {
         var x:XML = GameHost.staticOf("contraption.SaveManagerLocal", "getObjectListXml")(true);
         return "levelCount=" + x.levelCount + " highestSlotId=" + x.highestSlotId;
      }

      private function rowButtons() : Array
      {
         return findAll("OfflineRowButton");
      }

      private function backFromMenu() : void
      {
         press(find("MainMenuButton"));   // the game's menu Back button
      }

      /** Offline levels: main-menu button, download from Player Levels, list, delete, play offline. */
      public function scenario_offline() : Array
      {
         return boot().concat([
            [500,  function():void { gameLevelsBefore = gameLevelList(); note("game's own level list before: " + gameLevelsBefore); shot("20-main-menu"); press(byName("fcshellOfflineMenuButton")); }],
            [800,  function():void { shot("21-offline-empty"); Object(find("OfflineMenu")).close(); press(find("UserGenLevelsButton")); }],
            [7000, function():void { var r:Array = rowButtons(); note("row buttons: " + r.length + " icons=" + r.map(function(b:*, ...a):String { return b.icon; })); shot("22-browser"); press(r[0]); press(r[1]); press(r[2]); }],
            [5000, function():void { var r:Array = rowButtons(); note("after download icons=" + r.map(function(b:*, ...a):String { return b.icon; })); shot("23-downloaded"); press(r[2]); }],
            [300,  function():void { var r:Array = rowButtons(); note("row 3 after 1 tap: " + r[2].icon); shot("24-row-confirm"); press(r[2]); }],
            [300,  function():void { var r:Array = rowButtons(); note("row 3 after 2nd tap: " + r[2].icon + "; saved list=" + listNames()); backFromMenu(); }],
            [3000, function():void { press(byName("fcshellOfflineMenuButton")); }],
            [800,  function():void { shot("25-offline-list"); note("menu rows: " + listNames()); var bins:Array = findAll("IconButton").filter(function(b:*, ...a):Boolean { return b.icon == "trash"; }); press(bins[1]); }],
            [300,  function():void { shot("26-menu-confirm"); var c:Array = findAll("IconButton").filter(function(b:*, ...a):Boolean { return b.icon == "confirm"; }); press(c[0]); }],
            [500,  function():void { shot("27-after-delete"); note("after delete in menu: " + listNames()); note("game's own level list after: " + gameLevelList() + " (unchanged=" + (gameLevelList() == gameLevelsBefore) + ")"); var plays:Array = findAll("IconButton").filter(function(b:*, ...a):Boolean { return b.icon == "play"; }); press(plays[0]); }],
            [6000, function():void { shot("28-offline-play"); note("playing: " + canvasInfo() + "; title shown=" + titleText()); }]
         ]);
      }

      private function listNames() : String
      {
         return OfflineLevels.list().map(function(l:*, ...a):String { return l.name + "(" + l.id + ", by " + l.author + ")"; }).join(", ");
      }

      private function titleText() : String
      {
         var a:Object = GameHost.activeArena;
         if(!a) return "";
         for(var i:int = a.numChildren - 1; i >= 0; i--)
         {
            var t:Object = a.getChildAt(i);
            if(t is TextField && t.text) return t.text;
         }
         return "";
      }

      /** Update test, run 1: create saves through the game's own code paths. */
      public function scenario_savewrite() : Array
      {
         return boot().concat([
            [10,   function():void { GameHost.staticOf("contraption.Configuration", "getInstance")().setMute(true); Object(GameHost.game).loadLevel(1000); }],
            [7000, function():void {
               var player:Object = Object(GameHost.game).player;
               var d:XML = <saveDesign><name>UpdateTest</name><description>made by selftest</description><userId>0</userId><levelId>1000</levelId><isSolution>0</isSolution></saveDesign>;
               d.appendChild(player.getLevelXml());
               GameHost.staticOf("contraption.SaveManagerLocal", "saveObject")(d, false);
               OfflineLevels.download(1000, "selftest", function(ok:Boolean, msg:String):void { note("offline download: " + ok + " " + msg); });
            }],
            [4000, function():void { note(saveState()); }]
         ]);
      }

      /** Update test, run 2 (new process, rebuilt shell): everything from run 1 must still be there. */
      public function scenario_saveread() : Array
      {
         return boot().concat([
            [10, function():void { note(saveState()); }]
         ]);
      }

      /**
       * Backup run 1: make saves, export them, wipe them, stage the export for import, and
       * exit normally (so the game's in-memory saves get flushed over the wiped state first).
       */
      public function scenario_backupwrite() : Array
      {
         return scenario_savewrite().concat([
            [10,   function():void {
               var zip:ByteArray = SaveBackup.exportZip();
               write("export.zip", zip);
               note("exported " + zip.length + " bytes, entries: " + Zip.read(zip).map(function(e:*, ...a):String { return e.name; }).join(", "));
               // Wipe what we made.
               GameHost.staticOf("contraption.Configuration", "getInstance")().setMute(false);
               var designs:XML = GameHost.staticOf("contraption.SaveManagerLocal", "getObjectListXml")(false);
               for each(var d:XML in designs.design) GameHost.staticOf("contraption.SaveManagerLocal", "deleteObject")(int(d.saveSlot), false);
               OfflineLevels.remove(1000);
               note("after wipe: " + saveState());
               note("staged import of " + SaveBackup.stageImport(zip) + " save files");
            }],
            [10,   function():void {
               NativeApplication.nativeApplication.dispatchEvent(new Event(Event.DEACTIVATE));
               note("volume in background: " + SoundMixer.soundTransform.volume);
               NativeApplication.nativeApplication.dispatchEvent(new Event(Event.ACTIVATE));
               note("volume back in front: " + SoundMixer.soundTransform.volume);
            }]
         ]);
      }

      /** Backup run 2 (fresh launch): the staged import must have been applied at startup. */
      public function scenario_backupread() : Array
      {
         return boot().concat([
            [1500, function():void { shot("32-import-toast"); note("after import: " + saveState()); note("pending left: " + SaveBackup.hasPendingImport + "; undo backup: " + (SaveBackup.latestAutoBackup ? SaveBackup.latestAutoBackup.name : "none")); }],
         ]);
      }

      /** Stages <outDir>/../external.zip (made by another zip tool) for import. */
      public function scenario_importexternal() : Array
      {
         return boot().concat([
            [10, function():void {
               var bytes:ByteArray = SaveBackup.read(out.parent.resolvePath("external.zip"));
               note("external zip saves: " + SaveBackup.inspect(bytes).map(function(e:*, ...a):String { return e.rel; }).join(", "));
               note("staged " + SaveBackup.stageImport(bytes));
               try { SaveBackup.stageImport(new ByteArray()); } catch(e:Error) { note("empty file rejected: " + e.message); }
               SaveBackup.stageImport(bytes);
            }]
         ]);
      }

      private function saveState() : String
      {
         var muted:Boolean = GameHost.staticOf("contraption.Configuration", "getInstance")().isMuted();
         var designs:XML = GameHost.staticOf("contraption.SaveManagerLocal", "getObjectListXml")(false);
         var names:Array = [];
         for each(var d:XML in designs.design) names.push(String(d.name));
         return "muted=" + muted + " | local designs=" + names.join(",") + " | offline levels=" + listNames();
      }

      // --------------------------------------------------------------- helpers

      private var tapSeen:Boolean;
      private function tapTest() : void
      {
         tapSeen = false;
         var g:DisplayObject = GameHost.game;
         var spy:Function = function(e:MouseEvent):void { tapSeen = true; };
         g.addEventListener(MouseEvent.MOUSE_DOWN, spy);
         mouse(g, MouseEvent.MOUSE_DOWN, 1000, 600);
         var heldOk:Boolean = !tapSeen;
         mouse(g, MouseEvent.MOUSE_UP, 1000, 600);
         g.removeEventListener(MouseEvent.MOUSE_DOWN, spy);
         note("tap: held back on down=" + heldOk + ", delivered on up=" + tapSeen);
      }

      private function canvasInfo() : String
      {
         var a:Object = GameHost.activeArena;
         if(a == null)
         {
            return "no active arena";
         }
         var c:DisplayObject = a.arenaCanvas;
         return "scale=" + c.scaleX.toFixed(3) + " x=" + c.x.toFixed(1) + " y=" + c.y.toFixed(1);
      }

      /** The active arena's direct children (its HUD) with their class and bounds, in layout units. */
      private function hudInfo() : String
      {
         var a:DisplayObjectContainer = GameHost.activeArena as DisplayObjectContainer;
         if(a == null) return "hud: no arena";
         var out:Array = [];
         for(var i:int = 0; i < a.numChildren; i++)
         {
            var c:DisplayObject = a.getChildAt(i);
            var r:Rectangle = c.getBounds(GameHost.game);
            out.push(i + " " + getQualifiedClassName(c) + (c.visible ? "" : " (hidden)") + " at " + c.x.toFixed(0) + "," + c.y.toFixed(0) +
               " bounds " + r.x.toFixed(0) + "," + r.y.toFixed(0) + " " + r.width.toFixed(0) + "x" + r.height.toFixed(0));
         }
         var nl:String = String.fromCharCode(10) + "  ";
         // The game root's children and theirs (menuCanvas: menus, level, scene change).
         var g:DisplayObjectContainer = GameHost.game as DisplayObjectContainer;
         out.push("game root x=" + g.x);
         for(i = 0; i < g.numChildren; i++)
         {
            var gc:DisplayObject = g.getChildAt(i);
            out.push("root." + i + " " + getQualifiedClassName(gc) + " at " + gc.x.toFixed(0) + "," + gc.y.toFixed(0) + (gc.visible ? "" : " (hidden)"));
            var gcc:DisplayObjectContainer = gc as DisplayObjectContainer;
            for(var j:int = 0; gcc && j < gcc.numChildren; j++)
            {
               var o:DisplayObject = gcc.getChildAt(j);
               var mc:MovieClip = o as MovieClip;
               var b:Rectangle = o.getBounds(g);
               out.push("  ." + j + " " + getQualifiedClassName(o) + (o.visible ? "" : " (hidden)") + " bounds " + b.x.toFixed(0) + "," + b.y.toFixed(0) + " " + b.width.toFixed(0) + "x" + b.height.toFixed(0) +
                  (mc ? " frame " + mc.currentFrame + "/" + mc.totalFrames + " label " + mc.currentLabel + " playing " + mc.isPlaying : ""));
            }
         }
         return "hud: arena at " + a.x + "," + a.y + nl + out.join(nl);
      }

      /** Centre of the open level's build area (StartZone), in game root coordinates. */
      private function zone() : Point
      {
         var z:DisplayObject = find("StartZone", GameHost.activeArena as DisplayObjectContainer);
         var r:Rectangle = z.getBounds(GameHost.game);
         return new Point(r.x + r.width / 2, r.y + r.height / 2);
      }

      /** A point on the level well away from its build area, in game root coordinates. */
      private function away() : Point
      {
         var z:DisplayObject = find("StartZone", GameHost.activeArena as DisplayObjectContainer);
         var r:Rectangle = z.getBounds(GameHost.game);
         return new Point(r.x > 568 ? r.x - 150 : r.right + 150, Math.min(560, r.y + r.height / 2));
      }

      internal function byName(n:String, root:DisplayObjectContainer = null) : DisplayObject
      {
         root = root || stage;
         for(var i:int = 0; i < root.numChildren; i++)
         {
            var c:DisplayObject = root.getChildAt(i);
            if(c.name == n) return c;
            if(c is DisplayObjectContainer && c.visible)
            {
               var r:DisplayObject = byName(n, c as DisplayObjectContainer);
               if(r) return r;
            }
         }
         return null;
      }

      internal function find(className:String, root:DisplayObjectContainer = null) : DisplayObject
      {
         var all:Array = findAll(className, root);
         return all.length ? all[0] : null;
      }

      internal function findAll(className:String, root:DisplayObjectContainer = null, acc:Array = null) : Array
      {
         acc = acc || [];
         root = root || stage;
         for(var i:int = 0; i < root.numChildren; i++)
         {
            var c:DisplayObject = root.getChildAt(i);
            var n:String = getQualifiedClassName(c);
            if(n == className || n.substr(-className.length - 2) == "::" + className)
            {
               acc.push(c);
            }
            if(c is DisplayObjectContainer && c.visible)
            {
               findAll(className, c as DisplayObjectContainer, acc);
            }
         }
         return acc;
      }

      /** A tap on the centre of a display object, as the touch layer delivers it. */
      internal function press(o:DisplayObject) : void
      {
         if(o == null)
         {
            note("press: target not found");
            return;
         }
         var r:Rectangle = o.getBounds(o);
         mouse(o, MouseEvent.MOUSE_DOWN, r.x + r.width / 2, r.y + r.height / 2);
         mouse(o, MouseEvent.MOUSE_UP, r.x + r.width / 2, r.y + r.height / 2);
         mouse(o, MouseEvent.CLICK, r.x + r.width / 2, r.y + r.height / 2);
      }

      private function touch(type:String, id:int, x:Number, y:Number) : void
      {
         GameHost.game.dispatchEvent(new TouchEvent(type, true, false, id, id == 1 || id == 3, x, y));
      }

      private function mouse(target:DisplayObject, type:String, x:Number, y:Number) : void
      {
         target.dispatchEvent(new MouseEvent(type, true, false, x, y));
      }

      private function steps(list:Array) : void
      {
         if(list.length == 0)
         {
            return;
         }
         var s:Array = list.shift();
         setTimeout(function():void
         {
            try
            {
               s[1]();
            }
            catch(e:Error)
            {
               note("STEP ERROR: " + e.getStackTrace());
            }
            steps(list);
         }, s[0]);
      }

      internal function note(msg:String) : void
      {
         log.push(msg);
         Log.write("selftest: " + msg);
      }

      internal function shot(name:String) : void
      {
         var bd:BitmapData = new BitmapData(stage.stageWidth, stage.stageHeight, false, 0);
         bd.draw(stage);
         write(name + ".png", bd.encode(bd.rect, new PNGEncoderOptions()));
      }

      internal function write(name:String, data:*) : void
      {
         var fs:FileStream = new FileStream();
         fs.open(out.resolvePath(name), FileMode.WRITE);
         if(data is ByteArray)
         {
            fs.writeBytes(data);
         }
         else
         {
            fs.writeUTFBytes(String(data));
         }
         fs.close();
      }

      private function finish() : void
      {
         write("result.txt", log.join("\n") + "\n");
         if(!keepRunning) NativeApplication.nativeApplication.exit(0);
      }
   }
}
