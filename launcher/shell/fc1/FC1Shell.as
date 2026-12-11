package
{
   import fcshell.GameHost;
   import fcshell.GameProfile;
   import fcshell.Log;
   import fcshell.ShellBase;
   import flash.display.Loader;
   import flash.events.Event;
   import flash.events.UncaughtErrorEvent;
   import flash.system.ApplicationDomain;
   import flash.utils.ByteArray;

   /**
    * Fantastic Contraption 1 shell (packaged as Contraption.swf, loaded by the launcher).
    *
    * FC1's root class uses the stage at the start of its constructor, which a SWF created by
    * a Loader doesn't have yet. So the game's classes are defined from an in-memory copy of
    * the game file with no document class (SwfClasses; nothing runs), and the real root is an
    * FC1Root - our subclass of the game's root class that puts itself on the display list
    * before the game's constructor runs.
    */
   [SWF(width="1136", height="640", backgroundColor="#87bdf1", frameRate="30")]
   public class FC1Shell extends ShellBase
   {
      /** FC1Root, compiled as its own library (launcher/shell/fc1hook): see compile.sh. */
      [Embed(source="../../../build/stubs/fc1root/library.swf", mimeType="application/octet-stream")]
      private static const HOOK:Class;

      private var probe:Loader = new Loader();
      private var hook:Loader = new Loader();

      public function FC1Shell()
      {
         super(GameProfile.fc1());
      }

      override protected function loadGame(bytes:ByteArray) : void
      {
         // Define the game's classes without running any of its code: load an in-memory copy
         // with no document class (see SwfClasses). Then build the real root (FC1Root).
         var classesOnly:ByteArray;
         try
         {
            classesOnly = SwfClasses.withoutRootClass(bytes);
         }
         catch(e:Error)
         {
            Log.write("could not read the FC1 game file: " + e.message);
            return;
         }
         probe.uncaughtErrorEvents.addEventListener(UncaughtErrorEvent.UNCAUGHT_ERROR, onGameError);
         probe.contentLoaderInfo.addEventListener(Event.INIT, function(e:Event):void { build(); });
         probe.loadBytes(classesOnly, gameContext());
      }

      override protected function unloadGame() : void
      {
         try { probe.unloadAndStop(true); } catch(e:Error) {}
         try { hook.unloadAndStop(true); } catch(e:Error) {}
      }

      private function build() : void
      {
         if(!GameHost.domain.hasDefinition("contraption.Contraption"))
         {
            Log.write("FC1 classes not found in the game file");
            return;
         }
         // Now that the game's root class exists, define FC1Root (it extends it) ...
         hook.contentLoaderInfo.addEventListener(Event.INIT, function(e:Event):void
         {
            // ... and create the real game root.
            try
            {
               var root:Class = GameHost.domain.getDefinition("fcshell.fc1.FC1Root") as Class;
               root["parentForNext"] = gameLayer;
               new root();
            }
            catch(err:Error)
            {
               Log.write("FC1 start failed: " + err.getStackTrace());
               return;
            }
            gameStarted();
         });
         hook.loadBytes(new HOOK() as ByteArray, gameContext());
      }
   }
}
