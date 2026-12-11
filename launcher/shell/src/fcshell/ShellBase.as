package fcshell
{
   import fcshell.ui.UI;
   import flash.desktop.NativeApplication;
   import flash.display.Loader;
   import flash.display.Sprite;
   import flash.display.Stage;
   import flash.display.StageAspectRatio;
   import flash.display.StageOrientation;
   import flash.events.Event;
   import flash.events.KeyboardEvent;
   import flash.events.StageOrientationEvent;
   import flash.events.UncaughtErrorEvent;
   import flash.filesystem.File;
   import flash.geom.Matrix;
   import flash.media.SoundMixer;
   import flash.media.SoundTransform;
   import flash.system.ApplicationDomain;
   import flash.system.LoaderContext;
   import flash.ui.Keyboard;
   import flash.ui.Mouse;
   import flash.utils.ByteArray;
   import flash.utils.setTimeout;

   /**
    * Shared per-game shell (FC1Shell / FC2Shell subclass it with a GameProfile).
    *
    * The launcher (fcshell.launcher.LauncherMain) loads the chosen game's shell SWF into its
    * own application domain (both games use the same class names) and calls start(). The
    * shell then loads the player's own, unmodified game SWF from app storage (imported by the
    * launcher; nothing from the game ships in the app) into that domain and adds touch
    * gestures, orientation, backup, settings, undo and (FC1) offline levels on top.
    *
    * In the app each shell SWF has its game's original file name (Contraption.swf /
    * FantasticContraption2.swf), so each game's SharedObject saves live where the Steam
    * version keeps them, and the two games' saves never collide.
    */
   public class ShellBase extends Sprite
   {
      public static var profile:GameProfile;
      public static var undo:UndoHistory;
      public static var music:MusicPlayer;

      protected var gameLayer:Sprite = new Sprite();
      protected var overlay:Sprite = new Sprite();
      private var loader:Loader = new Loader();
      private var decorator:MenuDecorator;
      private var importMessage:String;
      private var foregroundSound:SoundTransform;
      private var started:Boolean;
      private var onQuit:Function;
      private static var current:ShellBase;

      public function ShellBase(p:GameProfile)
      {
         super();
         profile = p;
         GameHost.profile = p;
         addChild(gameLayer);
         addChild(overlay);
         // This shell's own domain (a child of the launcher's): the game is loaded into it.
         GameHost.init(gameLayer, loaderInfo.applicationDomain);
      }

      /**
       * Called by the launcher once this shell is on stage. quitCallback() is called after
       * Quit has shut the game down, so the launcher can show its home screen again.
       */
      public function start(args:Array, message:String, quitCallback:Function = null) : void
      {
         if(started)
         {
            return;
         }
         started = true;
         current = this;
         onQuit = quitCallback;
         importMessage = message;
         setUpOrientation();
         paintBars();
         Hooks.on(Screen.events, Event.RESIZE, function(e:Event):void { paintBars(); });

         var bytes:ByteArray;
         try
         {
            bytes = SaveBackup.read(File.applicationStorageDirectory.resolvePath(profile.gameSwf));
         }
         catch(e:Error)
         {
            Log.write("game file missing: " + e.message);
            UI.toast(overlay, "Game files are missing. Close the app and locate them again.", 300, 300, 60000);
            return;
         }
         loadGame(bytes);

         if(profile.settings)
         {
            // Before TouchGestures: it must see presses that TouchGestures holds back.
            overlay.addChild(new Magnifier(stage, gameLayer));
         }
         new TouchGestures(stage);
         new WideView(stage);
         if(profile.settings)
         {
            new SnapAssist(stage);
            new HudScaler(stage);
         }
         decorator = new MenuDecorator(overlay);
         if(profile.undo)
         {
            undo = new UndoHistory(stage, overlay, function():Boolean { return decorator.menuOpen; });
         }
         Hooks.on(stage, KeyboardEvent.KEY_DOWN, onKey, false, int.MAX_VALUE);
         if(profile.musicDir)
         {
            music = new MusicPlayer(stage, File.applicationStorageDirectory.resolvePath(profile.musicDir));
         }

         // Android keeps an app's audio playing in the background; silence it while we're not in front.
         Hooks.on(NativeApplication.nativeApplication, Event.DEACTIVATE, onBackground);
         Hooks.on(NativeApplication.nativeApplication, Event.ACTIVATE, onForeground);

         var i:int = args ? args.indexOf("--selftest") : -1;
         if(i >= 0 && args.length > i + 1)
         {
            new SelfTest(stage, args[i + 1], args.length > i + 2 ? args[i + 2] : null);
         }
      }

      /**
       * Fills the whole screen behind the game with its sky, so the bars beside the 16:9
       * picture (menus, or Full screen off) match the game.
       */
      private function paintBars() : void
      {
         graphics.clear();
         if(profile.sky != null)
         {
            var m:Matrix = new Matrix();
            m.createGradientBox(Screen.W, Screen.H, Math.PI / 2, 0, 0);
            graphics.beginGradientFill("linear", profile.sky, [1, 1], [0, 255], m);
            graphics.drawRect(Screen.left, Screen.top, Screen.right - Screen.left, Screen.bottom - Screen.top);
            graphics.endFill();
         }
      }

      /** Quit button: shut the game down and hand back to the launcher's home screen. */
      public static function quit() : void
      {
         if(current) current.shutDown();
      }

      private function shutDown() : void
      {
         Hooks.removeAll();
         if(decorator) decorator.closeMenu();
         SoundMixer.stopAll();
         SoundMixer.soundTransform = new SoundTransform(1);
         var game:Object = GameHost.game;
         try
         {
            // Leave any open level the game's own way (stops its physics and timers).
            var arena:Object = GameHost.activeArena;
            if(arena) arena.disposeMenu();
         }
         catch(e:Error)
         {
            Log.write("quit: disposeMenu: " + e.message);
         }
         // FC1's root sits in our layer; FC2's is a Loader's content (unloadGame removes it).
         try
         {
            if(game && game.parent && !(game.parent is Loader)) game.parent.removeChild(game);
         }
         catch(e:Error)
         {
            Log.write("quit: remove game: " + e.message);
         }
         try
         {
            // Drop the game's reference to itself so the old game can be freed.
            var root:Class = GameHost.domain.getDefinition(profile.rootClass) as Class;
            root[profile.instanceStatic] = null;
         }
         catch(e:Error)
         {
         }
         unloadGame();
         Mouse.show();                    // the games hide the system cursor in some modes
         stage.frameRate = 30;
         stage.focus = null;
         GameHost.blocked = false;
         GameHost.profile = null;          // back in the launcher: no game font any more
         current = null;
         if(onQuit != null) onQuit();
      }

      /** Unloads what loadGame loaded. FC1 overrides this. */
      protected function unloadGame() : void
      {
         try { loader.unloadAndStop(true); } catch(e:Error) {}
      }

      /** Loads the game SWF into this shell's domain. FC1 overrides this (see FC1Shell). */
      protected function loadGame(bytes:ByteArray) : void
      {
         gameLayer.addChild(loader);
         loader.uncaughtErrorEvents.addEventListener(UncaughtErrorEvent.UNCAUGHT_ERROR, onGameError);
         loader.contentLoaderInfo.addEventListener(Event.INIT, function(e:Event):void { gameStarted(); });
         loader.loadBytes(bytes, gameContext());
      }

      protected static function gameContext() : LoaderContext
      {
         var ctx:LoaderContext = new LoaderContext(false, GameHost.domain);
         ctx.allowCodeImport = true;
         return ctx;
      }

      protected function gameStarted() : void
      {
         Log.write("game started; on stage=" + (GameHost.game != null && GameHost.game.stage != null));
         if(importMessage)
         {
            var msg:String = importMessage;
            setTimeout(function():void { UI.toast(overlay, msg, 330, 590, 7000); }, 3000);
         }
      }

      protected function onGameError(e:UncaughtErrorEvent) : void
      {
         var err:Error = e.error as Error;
         Log.write("game error: " + (err ? err.getStackTrace() : e.error));
      }

      private function onBackground(e:Event) : void
      {
         if(foregroundSound == null)
         {
            foregroundSound = SoundMixer.soundTransform;
            SoundMixer.soundTransform = new SoundTransform(0);
         }
      }

      private function onForeground(e:Event) : void
      {
         if(foregroundSound != null)
         {
            SoundMixer.soundTransform = foregroundSound;
            foregroundSound = null;
         }
      }

      /**
       * Landscape only, but follow the device between the two landscape orientations
       * (descriptor: aspectRatio=landscape, autoOrients=true). Portrait is refused.
       */
      private function setUpOrientation() : void
      {
         if(!Stage.supportsOrientationChange)
         {
            return;
         }
         stage.autoOrients = true;
         stage.setAspectRatio(StageAspectRatio.LANDSCAPE);
         Hooks.on(stage, StageOrientationEvent.ORIENTATION_CHANGING, function(e:StageOrientationEvent):void
         {
            if(e.afterOrientation == StageOrientation.DEFAULT || e.afterOrientation == StageOrientation.UPSIDE_DOWN)
            {
               e.preventDefault();
            }
         });
      }

      private function onKey(e:KeyboardEvent) : void
      {
         // Android Back closes the shell's panels instead of quitting.
         if(e.keyCode == Keyboard.BACK && decorator.menuOpen)
         {
            e.preventDefault();
            e.stopImmediatePropagation();
            decorator.closeMenu();
         }
      }
   }
}
