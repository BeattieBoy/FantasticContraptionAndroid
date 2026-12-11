package fcshell
{
   /** Everything the shared shell needs to know that differs between FC1 and FC2. */
   public class GameProfile
   {
      /** "fc1" / "fc2". */
      public var id:String;
      /** The player's unmodified game SWF, imported by the launcher (path in app storage). */
      public var gameSwf:String;
      /** SharedObject (path "/") holding this game's shell settings. */
      public var settingsName:String;
      /** Fully qualified name of the game's root class, and its static holding the instance. */
      public var rootClass:String;
      public var instanceStatic:String;
      /** The arena's logical view, in game-root coordinates (Arena.limitCanvasMovement / scaleTo). */
      public var viewW:int;
      public var viewH:int;
      /**
       * FC1: horizontal pan limit is viewW/viewH * ARENA_HEIGHT and the minimum zoom is viewH/ARENA_HEIGHT.
       * FC2: horizontal pan limit is ARENA_WIDTH and the minimum zoom is viewW/ARENA_WIDTH.
       */
      public var widthFromHeight:Boolean;
      /** FC2's Arena.mouseWheel ignores the wheel unless the game's own pointer sprite is visible. */
      public var wheelNeedsPointer:Boolean;
      /** Settings screen: snap distance, toolbar size, zoom bubble. */
      public var settings:Boolean;
      /** Folder (in app storage) of music the game loads relatively; played by MusicPlayer (FC2). */
      public var musicDir:String;
      /** Undo / redo buttons in levels. */
      public var undo:Boolean;
      /** Online player-level downloads (FC1 only). */
      public var offlineDownloads:Boolean;
      /** Where the shell's buttons go on the game's main menu (in MainMenu coordinates). */
      public var menuButtonX:int;
      public var menuButtonY:int;
      public var menuButtonGap:int;
      /** The game's embedded font (name, and the class that embeds it, registered if needed). */
      public var fontName:String;
      public var fontClass:String;
      /**
       * The colours of the game's own sky gradient, drawn on its root (top, bottom); WideView
       * extends it across wide screens. Null: the game keeps the centred 16:9 picture.
       */
      public var sky:Array;
      /**
       * Colour of the bars beside the 16:9 picture on wider screens, for games that don't fill
       * them (FC1): its sky, so the bars blend in with the levels.
       */
      public var barColor:int = -1;
      /** Name used for the exported backup zip and its folder. */
      public var title:String;
      public var saveFolderName:String;
      public var steamAppId:String;

      public static function fc1() : GameProfile
      {
         var p:GameProfile = new GameProfile();
         p.id = "fc1";
         p.gameSwf = "games/fc1/Contraption.swf";
         p.settingsName = "fcshell_settings";
         p.rootClass = "contraption.Contraption";
         p.instanceStatic = "instance";
         p.viewW = 1136;
         p.viewH = 640;
         p.widthFromHeight = true;
         p.barColor = 0x87BDF1;   // Contraption(): beginFill(8895985), the levels' sky
         p.sky = [0x87BDF1, 0x87BDF1];
         p.wheelNeedsPointer = false;
         p.offlineDownloads = true;
         p.settings = true;
         p.undo = true;
         p.menuButtonX = 10;     // below the game's Sign In / New User buttons (y = 100, 160)
         p.menuButtonY = 220;
         p.menuButtonGap = 60;
         p.fontName = "contraptionFont";
         p.fontClass = "NIOBRG___TTF$229804c3b92454d1997bfdf94d7bcd191584957692";
         p.title = "Fantastic Contraption";
         p.saveFolderName = "FantasticContraption1-saves";
         p.steamAppId = "com.northwaygames.FantasticContraption1";
         return p;
      }

      public static function fc2() : GameProfile
      {
         var p:GameProfile = new GameProfile();
         p.id = "fc2";
         p.gameSwf = "games/fc2/FantasticContraption2.swf";
         p.settingsName = "fcshell_settings_fc2";
         p.musicDir = "games/fc2/music";
         p.sky = [0xBFD7FF, 0x4A6DF5];   // Contraption(): [12572671, 4877813]
         p.rootClass = "Contraption";
         p.instanceStatic = "cInstance";
         p.viewW = 700;
         p.viewH = 500;
         p.widthFromHeight = false;
         p.wheelNeedsPointer = true;
         p.offlineDownloads = false;
         p.settings = true;
         p.undo = true;
         // FC2's MainMenu is a 700x500 panel at (218, 70); put our button in the empty
         // margin to its left (stage x = 30, y = 280).
         p.menuButtonX = -188;
         p.menuButtonY = 210;
         p.menuButtonGap = 60;
         p.fontName = "Niobium";
         p.fontClass = "NIOBRG___TTF$f0830c156c092551a645a288250ad9e11674745373";
         p.title = "Fantastic Contraption 2";
         p.saveFolderName = "FantasticContraption2-saves";
         p.steamAppId = "com.northwaygames.FantasticContraption2";
         return p;
      }
   }
}
