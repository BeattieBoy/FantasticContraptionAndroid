package fcshell
{
   import fcshell.ui.IconButton;
   import flash.display.Sprite;
   import flash.display.Stage;
   import flash.events.Event;
   import flash.events.MouseEvent;
   import flash.utils.getQualifiedClassName;

   /**
    * Undo / redo for the player's contraption (FC1 has none of its own).
    *
    * A few times a second, while no finger is down and the level isn't running, the player
    * parts (Player.getLevelXml().playerBlocks) are compared with the current history entry;
    * any difference (build, delete, move) becomes a new entry. Undo/redo restore an entry
    * with the game's own Player.loadFromXml, which rebuilds the parts and the piece count.
    * Only parts are recorded, so the selected tool, zoom and scroll are never changed.
    * History is per level (reset when a new Player arena appears).
    */
   public class UndoHistory
   {
      private static const MAX:int = 100;
      /** The shell's in-level buttons (undo, redo, settings): size, gap, and inset from the screen edge. */
      public static const SIZE:int = 60, GAP:int = 12, EDGE:int = 22;

      private var stage:Stage;
      private var isBlocked:Function;     // true while a shell panel is open
      private var arena:Object;
      private var levels:Array = [];      // full level XML per entry
      private var keys:Array = [];        // playerBlocks XML string per entry (for comparing)
      private var index:int = -1;
      private var pressing:Boolean;
      private var frame:int;
      private var stepFrame:int = -1000;  // frame of the last undo/redo
      public var undoButton:IconButton = new IconButton(IconButton.UNDO, SIZE);
      public var redoButton:IconButton = new IconButton(IconButton.REDO, SIZE);

      /** Top-right column: undo, redo; returns the y below them for the next button. */
      public static const BOTTOM:int = EDGE + 2 * (SIZE + GAP);

      public function UndoHistory(stage:Stage, overlay:Sprite, isBlocked:Function)
      {
         this.stage = stage;
         this.isBlocked = isBlocked;
         for each(var b:IconButton in [undoButton, redoButton])
         {
            b.x = WideView.hudRight - SIZE - EDGE;
            b.visible = false;
            b.addEventListener(MouseEvent.MOUSE_DOWN, function(e:MouseEvent):void { e.stopPropagation(); });
            overlay.addChildAt(b, 0);
         }
         undoButton.name = "fcshellUndo";
         redoButton.name = "fcshellRedo";
         undoButton.y = EDGE;
         redoButton.y = EDGE + SIZE + GAP;
         undoButton.addEventListener(MouseEvent.CLICK, function(e:MouseEvent):void { step(-1); });
         redoButton.addEventListener(MouseEvent.CLICK, function(e:MouseEvent):void { step(1); });

         Hooks.on(stage, MouseEvent.MOUSE_DOWN, function(e:MouseEvent):void { pressing = true; }, true, int.MAX_VALUE);
         Hooks.on(stage, MouseEvent.MOUSE_UP, function(e:MouseEvent):void { pressing = false; }, true, int.MAX_VALUE);
         Hooks.on(stage, Event.DEACTIVATE, function(e:Event):void { pressing = false; });
         Hooks.on(stage, Event.ENTER_FRAME, onFrame);
         // Keep the column at the screen's right edge (beyond 1136 on wide screens).
         var place:Function = function(e:Event):void { undoButton.x = redoButton.x = WideView.hudRight - SIZE - EDGE; };
         Hooks.on(Screen.events, Event.RESIZE, place);
         Hooks.on(Settings.events, Event.CHANGE, place);   // Full screen on/off
      }

      private function onFrame(e:Event) : void
      {
         var a:Object = GameHost.activeArena;
         // Normal levels only (not tutorials or the level editor).
         if(a != null && getQualifiedClassName(a) != "contraption::Player")
         {
            a = null;
         }
         // A different level: start a new history. No active level (a pop-up such as FC1's
         // "level complete" box has focus, or a menu) only hides the buttons: the same level
         // can come back with its history intact.
         if(a != null && a !== arena)
         {
            arena = a;
            levels = [];
            keys = [];
            index = -1;
         }
         var show:Boolean = a != null && !isBlocked();
         undoButton.visible = redoButton.visible = show;
         if(!show)
         {
            return;
         }
         var running:Boolean = arena.isRunning();
         if(++frame % 8 == 0 && !running && !pressing && TouchGestures.fingers == 0)
         {
            record();
         }
         setEnabled(undoButton, !running && index > 0);
         setEnabled(redoButton, !running && index < levels.length - 1);
      }

      private static function setEnabled(b:IconButton, on:Boolean) : void
      {
         b.alpha = on ? 1 : 0.35;
      }

      /** Adds a history entry if the parts differ from the current one. */
      public function record() : void
      {
         if(arena == null)
         {
            return;
         }
         var xml:XML = arena.getLevelXml();
         if(xml == null || xml.playerBlocks.children().length() == 0)
         {
            return;   // level not loaded yet (every level has goal pieces)
         }
         var key:String = keyOf(xml);
         if(index >= 0 && keys[index] == key)
         {
            return;
         }
         if(frame - stepFrame < 60 && index >= 0)
         {
            Log.write("undo: parts changed right after undo/redo (" + (frame - stepFrame) + " frames) | restored: " + keys[index] + " | now: " + key);
         }
         levels.splice(index + 1);
         keys.splice(index + 1);
         levels.push(xml.copy());
         keys.push(key);
         if(levels.length > MAX)
         {
            levels.shift();
            keys.shift();
         }
         index = levels.length - 1;
      }

      /**
       * The player's parts as text for comparing, with every decimal number rounded to 3 places.
       * Reloading a contraption (undo/redo) brings angles and sizes back with floating-point
       * noise (0.6999999999999994 -> 0.6999999999999991); compared exactly, that looked like a
       * new change, which recorded an entry and cleared redo straight after every undo.
       */
      private static function keyOf(xml:XML) : String
      {
         return xml.playerBlocks.toXMLString().replace(/-?\d+\.\d+(e-?\d+)?/gi, function(m:String, ...rest):String
         {
            var v:Number = Math.round(Number(m) * 1000) / 1000;
            return String(v == 0 ? 0 : v);   // no "-0"
         });
      }

      /** -1 = undo, +1 = redo. */
      public function step(dir:int) : void
      {
         if(arena == null || arena.isRunning())
         {
            return;
         }
         record();   // capture anything not yet recorded first
         var i:int = index + dir;
         if(i < 0 || i >= levels.length)
         {
            return;
         }
         index = i;
         stepFrame = frame;
         try
         {
            // FC1: loadFromXml(xml). FC2: loadFromXml(xml, false) - false is what its own level loading passes.
            // After a run, both games keep returning their pre-run copy of the level
            // (Player.currentLevelXml) from getLevelXml() until the player edits with the game's
            // own tools. Drop it, or we'd keep reading the pre-run parts after restoring and
            // record them straight over the undo.
            arena.currentLevelXml = null;
            var load:Function = arena.loadFromXml;
            if(load.length >= 2) load(XML(levels[i]).copy(), false);
            else load(XML(levels[i]).copy());
            arena.currentLevelXml = null;
         }
         catch(err:Error)
         {
            Log.write("undo/redo restore failed: " + err.getStackTrace());
         }
      }

      public function get canUndo() : Boolean { return index > 0; }
      public function get canRedo() : Boolean { return index < levels.length - 1; }
      public function get size() : int { return levels.length; }
   }
}
