package fcshell
{
   import flash.display.DisplayObject;
   import flash.display.Stage;
   import flash.events.Event;
   import flash.events.MouseEvent;
   import flash.geom.Point;

   /**
    * Larger connection snapping / touch tolerance for FC1, without changing game code.
    *
    * The game's distance checks are fixed numbers multiplied by a scale:
    *   rods & wheels   (BlockCollection.createRod/createWheel): dist * arenaCanvas.scaleX < 10
    *   grab, delete, move joint (Player.mouseDown/beginMoving): dist * Player.scaleX < 8 / 20
    * While the game handles a press/move/release, we shrink that scale by the snap factor
    * *around the finger*, so every coordinate the game reads at the finger is unchanged,
    * but the "is it close enough" tests allow factor x the distance. The original transform
    * is put back before the frame renders (and the change is invisible).
    *
    *  - press:   scale the Player (grab / delete / joint radius)
    *  - move & release of a building or moving action: scale arenaCanvas (rod/wheel snap, preview)
    *    Pans are left alone: the game only sends "startAction" for non-pan actions.
    */
   public class SnapAssist
   {
      private var stage:Stage;
      private var applied:Array = [];      // [{o, sx, sy, x, y, tx, ty}]
      private var actionActive:Boolean;    // current press started a build/move action
      private var sawAction:Boolean;

      public function SnapAssist(stage:Stage)
      {
         this.stage = stage;
         // Just after TouchGestures (which may hold presses back) in the capture phase.
         for each(var t:String in [MouseEvent.MOUSE_DOWN, MouseEvent.MOUSE_MOVE, MouseEvent.MOUSE_UP])
         {
            Hooks.on(stage, t, before, true, int.MAX_VALUE - 1);
            Hooks.on(stage, t, after, false, int.MIN_VALUE);   // runs last (mouseUp lives on stage)
         }
         Hooks.on(stage, Event.RENDER, after);                 // fallback if propagation was stopped
      }

      private function get factor() : Number
      {
         return Settings.snap;
      }

      private function before(e:MouseEvent) : void
      {
         restore();
         var arena:Object = GameHost.activeArena;
         if(arena == null || factor == 1)
         {
            if(e.type == MouseEvent.MOUSE_UP) actionActive = false;
            return;
         }
         var game:DisplayObject = GameHost.game;
         // Press/move: the game's listeners are on its root (and may stop propagation), so
         // restore right after them there. Release: the game's handler is on the stage, so
         // only the stage listener (registered last, lowest priority) may restore.
         if(e.type != MouseEvent.MOUSE_UP)
         {
            game.addEventListener(e.type, after, false, int.MIN_VALUE);
         }
         stage.invalidate();

         if(e.type == MouseEvent.MOUSE_DOWN)
         {
            sawAction = false;
            game.addEventListener("startAction", onStartAction);
            shrink(arena as DisplayObject);
         }
         else if(actionActive)
         {
            shrink(arena.arenaCanvas as DisplayObject);
         }
         if(e.type == MouseEvent.MOUSE_UP)
         {
            actionActive = false;
         }
      }

      private function onStartAction(e:Event) : void
      {
         sawAction = true;
      }

      private function after(e:Event) : void
      {
         var game:DisplayObject = GameHost.game;
         if(game)
         {
            game.removeEventListener(MouseEvent.MOUSE_DOWN, after);
            game.removeEventListener(MouseEvent.MOUSE_MOVE, after);
            game.removeEventListener(MouseEvent.MOUSE_UP, after);
            if(game.hasEventListener("startAction"))
            {
               game.removeEventListener("startAction", onStartAction);
               actionActive = sawAction;
            }
         }
         restore();
      }

      /** Scale o by 1/factor around the finger, keeping o's local point under the finger fixed. */
      private function shrink(o:DisplayObject) : void
      {
         if(o == null || o.parent == null)
         {
            return;
         }
         var g:Point = new Point(stage.mouseX, stage.mouseY);
         var local:Point = o.globalToLocal(g);
         var rec:Object = {o: o, sx: o.scaleX, sy: o.scaleY, x: o.x, y: o.y};
         o.scaleX /= factor;
         o.scaleY /= factor;
         var p:Point = o.parent.globalToLocal(g);
         o.x = p.x - local.x * o.scaleX;
         o.y = p.y - local.y * o.scaleY;
         rec.tx = o.x;
         rec.ty = o.y;
         applied.push(rec);
      }

      /** Put transforms back, keeping any position change the game made meanwhile. */
      private function restore() : void
      {
         while(applied.length)
         {
            var r:Object = applied.pop();
            var o:DisplayObject = r.o;
            var dx:Number = o.x - r.tx, dy:Number = o.y - r.ty;
            o.scaleX = r.sx;
            o.scaleY = r.sy;
            o.x = r.x + dx;
            o.y = r.y + dy;
         }
      }
   }
}
