package fcshell
{
   import flash.display.DisplayObject;
   import flash.display.DisplayObjectContainer;
   import flash.display.Stage;
   import flash.events.Event;
   import flash.events.IOErrorEvent;
   import flash.filesystem.File;
   import flash.media.Sound;
   import flash.media.SoundChannel;
   import flash.net.URLRequest;

   /**
    * FC2 loads its music from "music/..." next to the app's own files, where the player's
    * imported files can't be. The game's music therefore fails to load (silently), and this
    * plays it instead from app storage, with the same rules as the game: the menu track in
    * menus; a random arena track (never the previous one) for each level; nothing while the
    * game's own mute setting is on. The game's own music engine is kept switched off
    * (see silenceGameMusic). The music is optional: only the tracks that were imported are
    * played (no menu track: silent menus; no arena tracks: silent levels).
    */
   public class MusicPlayer
   {
      private static const MENU:String = "mix4b.mp3";
      private static const ARENA:Array = ["mix1.mp3", "mix2.mp3", "ts-2.mp3", "contraption3mix1.mp3", "contraption4mix4.mp3"];

      private var sounds:Object = {};
      private var arenaTracks:Array = [];  // the ARENA tracks that were imported
      private var channel:SoundChannel;
      private var playing:String;          // file name now playing
      private var arena:Object;            // the level the current arena track belongs to
      private var lastArena:int = -1;
      private var frame:int;

      public function MusicPlayer(stage:Stage, musicDir:File)
      {
         for each(var name:String in ARENA.concat(MENU))
         {
            if(!musicDir.resolvePath(name).exists) continue;
            if(name != MENU) arenaTracks.push(name);
            var s:Sound = new Sound();
            s.addEventListener(IOErrorEvent.IO_ERROR, function(e:IOErrorEvent):void { Log.write("music: " + e.text); });
            s.load(new URLRequest(musicDir.resolvePath(name).url));
            sounds[name] = s;
         }
         Hooks.on(stage, Event.ENTER_FRAME, function(e:Event):void
         {
            silenceGameMusic();
            if(++frame % 10 == 0) update();
         });
      }

      /**
       * The game's own Music object can't load its tracks, and if it is unmuted it calls
       * Sound.play() on them, which throws ("Invalid sound") and aborts opening a level.
       * Keep its internal switch off; the game's mute *setting* (Configuration, the speaker
       * button) still decides whether this player plays.
       */
      private static function silenceGameMusic() : void
      {
         // Only once the game exists: creating its Music (and Configuration) from here first
         // would tie the game's settings save to this code's SWF instead of the game's.
         if(GameHost.game == null) return;
         try
         {
            var m:Object = GameHost.staticOf("contraption.Music", "getInstance")();
            if(m) m.setMute(true);
         }
         catch(e:Error)
         {
         }
      }

      private function update() : void
      {
         var muted:Boolean = true;
         try { muted = GameHost.staticOf("contraption.Configuration", "getInstance")().isMuted(); } catch(e:Error) {}
         if(muted || GameHost.game == null)
         {
            stop();
            arena = null;
            return;
         }
         var a:Object = currentArena();
         if(a == null)
         {
            arena = null;
            play(MENU);
         }
         else if(a !== arena)
         {
            arena = a;
            if(arenaTracks.length == 0)
            {
               stop();
               return;
            }
            var i:int;
            do { i = int(Math.random() * arenaTracks.length); } while(i == lastArena && arenaTracks.length > 1);
            lastArena = i;
            play(arenaTracks[i], true);
         }
      }

      /** Any level (including tutorials and the editor) currently shown by the game. */
      private static function currentArena() : Object
      {
         var arenaClass:Class = GameHost.domain.hasDefinition("contraption.Arena") ?
            GameHost.domain.getDefinition("contraption.Arena") as Class : null;
         var g:DisplayObjectContainer = GameHost.game as DisplayObjectContainer;
         if(arenaClass == null || g == null) return null;
         for(var i:int = 0; i < g.numChildren; i++)
         {
            var c:DisplayObjectContainer = g.getChildAt(i) as DisplayObjectContainer;
            if(c == null) continue;
            for(var j:int = c.numChildren - 1; j >= 0; j--)
            {
               var d:DisplayObject = c.getChildAt(j);
               if(d is arenaClass && d.visible) return d;
            }
         }
         return null;
      }

      private function play(name:String, restart:Boolean = false) : void
      {
         if(playing == name && channel != null && !restart) return;
         stop();
         var s:Sound = sounds[name];
         if(s == null || s.bytesTotal == 0 || s.bytesLoaded < s.bytesTotal) return;   // still loading: retried next update
         channel = s.play(0, int.MAX_VALUE);
         playing = name;
      }

      private function stop() : void
      {
         if(channel)
         {
            channel.stop();
            channel = null;
         }
         playing = null;
      }

      public function get nowPlaying() : String
      {
         return playing;
      }

      /** For tests: mute state and how much of each track has loaded. */
      public function get debugState() : String
      {
         var muted:* = "?";
         try { muted = GameHost.staticOf("contraption.Configuration", "getInstance")().isMuted(); } catch(e:Error) { muted = e.message; }
         var out:Array = ["muted=" + muted];
         for(var n:String in sounds) out.push(n + "=" + sounds[n].bytesLoaded + "/" + sounds[n].bytesTotal);
         return out.join(" ");
      }
   }
}
