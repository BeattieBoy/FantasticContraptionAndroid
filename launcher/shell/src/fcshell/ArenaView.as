package fcshell
{
   import flash.display.DisplayObject;
   import flash.display.Stage;
   import flash.events.MouseEvent;
   import flash.geom.Point;

   /**
    * Pans/zooms the game's arena (Arena.arenaCanvas, a public Sprite) directly.
    *
    * Arena.update() animates arenaCanvas.scaleX toward the protected Arena.targetScale
    * and only acts when they differ by > 0.01. We keep targetScale in step with our
    * scale by sending the game the same mouse-wheel events it already handles
    * (targetScale += delta / 50), so the game never fights the gesture.
    */
   public class ArenaView
   {
      private var stage:Stage;
      private var arena:Object;
      private var canvas:DisplayObject;
      private var target:Number;      // our exact copy of Arena.targetScale
      private var minScale:Number;
      private var maxScale:Number;
      private var arenaHeight:Number;
      private var arenaWidth:Number;
      private var W:int, H:int;               // the game's logical view (GameProfile.viewW/H)
      private var p:GameProfile = ShellBase.profile;

      public function ArenaView(stage:Stage, arena:Object)
      {
         this.stage = stage;
         this.arena = arena;
         this.canvas = arena.arenaCanvas as DisplayObject;
         W = p.viewW;
         H = p.viewH;
         arenaHeight = GameHost.staticOf("contraption.Arena", "ARENA_HEIGHT");
         arenaWidth = GameHost.staticOf("contraption.Arena", "ARENA_WIDTH");
         maxScale = GameHost.staticOf("contraption.Arena", "MAXIMUM_SCALE");
         // Same lower bound as the game's Arena.limitZoom().
         minScale = p.widthFromHeight ? H / arenaHeight : W / arenaWidth;
         // Learn targetScale exactly: a huge negative wheel clamps it to minScale (Arena.limitZoom).
         wheel(-1000000);
         target = minScale;
         syncTarget(canvas.scaleX);
      }

      public function get valid() : Boolean
      {
         return canvas != null && canvas.stage != null;
      }

      /**
       * Two-finger update: the arena point that was under `fromPt` ends up under `toPt`,
       * after multiplying the zoom by `factor`. Points are in stage coordinates.
       */
      public function move(fromPt:Point, toPt:Point, factor:Number) : void
      {
         if(!valid)
         {
            return;
         }
         var s:Number = canvas.scaleX * factor;
         s = Math.max(minScale, Math.min(maxScale, s));
         var anchor:Point = canvas.globalToLocal(fromPt);
         syncTarget(s);
         canvas.scaleX = canvas.scaleY = s;
         var p:Point = canvas.parent.globalToLocal(toPt);
         canvas.x = p.x - anchor.x * s;
         canvas.y = p.y - anchor.y * s;
         limitCanvasMovement();
      }

      /** Send wheel deltas so Arena.targetScale lands within 0.01 of s. */
      private function syncTarget(s:Number) : void
      {
         var delta:int = Math.round((s - target) * 50);
         if(delta != 0)
         {
            wheel(delta);
            target += delta / 50;
            target = Math.max(minScale, Math.min(maxScale, target));
         }
      }

      private function wheel(delta:int) : void
      {
         // FC2's Arena.mouseWheel ignores the wheel while the game's pointer sprite is hidden.
         var pointer:DisplayObject = p.wheelNeedsPointer ? gamePointer() : null;
         var wasVisible:Boolean = pointer ? pointer.visible : true;
         if(pointer)
         {
            pointer.visible = true;
         }
         // Arena listens for mouseWheel on the stage (via GlobalListener).
         stage.dispatchEvent(new MouseEvent(MouseEvent.MOUSE_WHEEL, true, false, 0, 0, null, false, false, false, false, delta));
         if(pointer)
         {
            pointer.visible = wasVisible;
         }
      }

      /**
       * The game's pointer sprite (a direct child of the game root): a MousePointer or one of
       * its subclasses (DragPointer, MovePointer, BuildingPointer...), depending on the tool.
       */
      private static function gamePointer() : DisplayObject
      {
         var g:Object = GameHost.game;
         var pointerClass:Class = GameHost.domain.hasDefinition("contraption.MousePointer") ?
            GameHost.domain.getDefinition("contraption.MousePointer") as Class : null;
         for(var i:int = 0; g && pointerClass && i < g.numChildren; i++)
         {
            var c:DisplayObject = g.getChildAt(i);
            if(c is pointerClass)
            {
               return c;
            }
         }
         return null;
      }

      /** Same clamping as the game's protected Arena.limitCanvasMovement(). */
      private function limitCanvasMovement() : void
      {
         var game:DisplayObject = GameHost.game;
         var tl:Point = canvas.globalToLocal(game.localToGlobal(new Point(0, 0)));
         var br:Point = canvas.globalToLocal(game.localToGlobal(new Point(W, H)));
         var w:int = p.widthFromHeight ? W / H * arenaHeight : arenaWidth;
         if(tl.x < -w / 2)
         {
            canvas.x = w / 2 * canvas.scaleX;
         }
         else if(br.x > w / 2)
         {
            canvas.x = -(w / 2 * canvas.scaleX - W);
         }
         if(tl.y < -arenaHeight / 2)
         {
            canvas.y = arenaHeight / 2 * canvas.scaleX;
         }
         else if(br.y > arenaHeight / 2)
         {
            canvas.y = -(arenaHeight / 2 * canvas.scaleX - H);
         }
      }
   }
}
