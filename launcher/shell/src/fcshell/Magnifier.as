package fcshell
{
   import flash.display.Bitmap;
   import flash.display.BitmapData;
   import flash.display.DisplayObject;
   import flash.display.DisplayObjectContainer;
   import flash.display.Shape;
   import flash.display.SimpleButton;
   import flash.display.Sprite;
   import flash.display.Stage;
   import flash.events.Event;
   import flash.events.MouseEvent;
   import flash.filters.DropShadowFilter;
   import flash.geom.Matrix;
   import flash.geom.Point;
   import flash.geom.Rectangle;
   import flash.system.ApplicationDomain;
   import flash.utils.getQualifiedClassName;

   /**
    * Zoom bubble: while one finger is down in a level, shows a magnified circle of what is
    * under it, placed above the finger (beside it near the top edge) so the finger doesn't
    * cover it. Magnification = Settings.bubble (0 = off), size = Settings.bubbleSize.
    * Not shown for touches that start on the toolbar or any button; hidden during
    * two-finger gestures and while the finger pans the level.
    */
   public class Magnifier extends Sprite
   {
      public static const BASE_R:int = 72;     // bubble radius at 100% (stage units)
      private static const GAP:int = 46;       // finger to bubble edge

      private var stage_:Stage;
      private var source:DisplayObject;
      private var r:int;
      private var bmd:BitmapData;
      private var down:Boolean;
      private var canvasAtDown:Object;

      public function Magnifier(stage:Stage, source:DisplayObject)
      {
         stage_ = stage;
         this.source = source;
         mouseEnabled = mouseChildren = false;
         visible = false;
         filters = [new DropShadowFilter(4, 60, 0, 0.45, 10, 10)];
         build();
         Settings.events.addEventListener(Event.CHANGE, function(e:Event):void { build(); });

         // Same priority as TouchGestures but registered before it (ShellBase), so presses are
         // seen immediately even when TouchGestures holds them back.
         Hooks.on(stage, MouseEvent.MOUSE_DOWN, onDown, true, int.MAX_VALUE);
         Hooks.on(stage, MouseEvent.MOUSE_UP, onUp, true, int.MAX_VALUE);
         Hooks.on(stage, MouseEvent.MOUSE_UP, onUp);   // target is the stage itself
         Hooks.on(stage, Event.MOUSE_LEAVE, function(e:Event):void { hide(); });
         Hooks.on(stage, Event.DEACTIVATE, function(e:Event):void { hide(); });
         Hooks.on(stage, Event.ENTER_FRAME, onFrame);
      }

      /** (Re)creates the bubble graphics for the current size setting. */
      private function build() : void
      {
         var nr:int = Math.round(BASE_R * Settings.bubbleSize);
         if(nr == r)
         {
            return;
         }
         r = nr;
         removeChildren();
         if(bmd)
         {
            bmd.dispose();
         }
         bmd = new BitmapData(r * 2, r * 2, false, 0);
         var bmp:Bitmap = new Bitmap(bmd, "auto", true);
         bmp.x = bmp.y = -r;
         addChild(bmp);
         var mask:Shape = new Shape();
         mask.graphics.beginFill(0);
         mask.graphics.drawCircle(0, 0, r);
         addChild(mask);
         bmp.mask = mask;
         var ring:Shape = new Shape();
         ring.graphics.lineStyle(5, 0xFFFFFF);
         ring.graphics.drawCircle(0, 0, r);
         ring.graphics.lineStyle(2, 0x2450FF);
         ring.graphics.drawCircle(0, 0, r + 2.5);
         // Crosshair marking the exact point under the finger.
         ring.graphics.lineStyle(1.5, 0xFF2020, 0.9);
         ring.graphics.moveTo(-9, 0); ring.graphics.lineTo(-3, 0);
         ring.graphics.moveTo(3, 0); ring.graphics.lineTo(9, 0);
         ring.graphics.moveTo(0, -9); ring.graphics.lineTo(0, -3);
         ring.graphics.moveTo(0, 3); ring.graphics.lineTo(0, 9);
         addChild(ring);
      }

      private function onDown(e:MouseEvent) : void
      {
         // A quick tap reaches the game as a replayed press *after* the release
         // (TouchGestures); it is not a new touch.
         if(TouchGestures.isReplay(e))
         {
            return;
         }
         var arena:Object = GameHost.activeArena;
         if(Settings.bubble <= 0 || arena == null || TouchGestures.fingers > 1 || onControl(e.target as DisplayObject) ||
            !nearBuildArea(arena, new Point(e.stageX, e.stageY)))
         {
            return;
         }
         down = true;
         var c:DisplayObject = arena.arenaCanvas;
         canvasAtDown = {x: c.x, y: c.y, s: c.scaleX};
      }

      /** Layout units around the build area where a touch still shows the bubble. */
      private static const BUILD_MARGIN:int = 40;

      /**
       * True if a touch at `stagePt` is in or near the level's build area (its StartZone), the
       * only place parts can be built or changed; elsewhere a drag pans the level, which needs
       * no bubble. In the level editor everything can be edited, so it is always true there.
       */
      private static function nearBuildArea(arena:Object, stagePt:Point) : Boolean
      {
         var d:ApplicationDomain = GameHost.domain;
         var editorClass:Class = d.hasDefinition("contraption.Editor") ? d.getDefinition("contraption.Editor") as Class : null;
         var zoneClass:Class = d.hasDefinition("contraption.StartZone") ? d.getDefinition("contraption.StartZone") as Class : null;
         if(zoneClass == null || (editorClass && arena is editorClass))
         {
            return true;
         }
         // Arena.startZone is protected; it sits in arenaCanvas > arenaBackgroundCanvas.
         var zone:DisplayObject = findZone(arena.arenaCanvas as DisplayObjectContainer, zoneClass, 2);
         if(zone == null)
         {
            return true;
         }
         var r:Rectangle = zone.getBounds(zone.stage);
         var m:Number = BUILD_MARGIN * Screen.scale;
         r.inflate(m, m);
         return r.containsPoint(stagePt);
      }

      private static function findZone(c:DisplayObjectContainer, zoneClass:Class, depth:int) : DisplayObject
      {
         for(var i:int = 0; c && i < c.numChildren; i++)
         {
            var o:DisplayObject = c.getChildAt(i);
            if(o is zoneClass)
            {
               return o;
            }
            if(depth > 1 && o is DisplayObjectContainer)
            {
               var z:DisplayObject = findZone(o as DisplayObjectContainer, zoneClass, depth - 1);
               if(z) return z;
            }
         }
         return null;
      }

      /** True if the touch started on the toolbar, a game button, or one of the shell's buttons. */
      private static function onControl(o:DisplayObject) : Boolean
      {
         var buttonClass:Class = GameHost.domain.hasDefinition("contraption.menu.Button") ?
            GameHost.domain.getDefinition("contraption.menu.Button") as Class : null;
         for(; o != null; o = o.parent)
         {
            if(getQualifiedClassName(o) == "DashboardImpl" || o is SimpleButton ||
               (buttonClass && o is buttonClass) || (o is Sprite && Sprite(o).buttonMode))
            {
               return true;
            }
         }
         return false;
      }

      private function onUp(e:MouseEvent) : void
      {
         hide();
      }

      private function hide() : void
      {
         down = false;
         visible = false;
      }

      private function onFrame(e:Event) : void
      {
         if(!down)
         {
            return;
         }
         var arena:Object = GameHost.activeArena;
         if(arena == null || TouchGestures.fingers > 1)
         {
            hide();
            return;
         }
         // A drag that moves the level is a pan: nothing useful to magnify.
         var c:DisplayObject = arena.arenaCanvas;
         if(c.scaleX == canvasAtDown.s && (Math.abs(c.x - canvasAtDown.x) > 2 || Math.abs(c.y - canvasAtDown.y) > 2))
         {
            hide();
            return;
         }
         var m:Number = Settings.bubble;
         // The finger in layout coordinates (the stage itself is in device pixels).
         var f:Point = parent.globalToLocal(new Point(stage_.mouseX, stage_.mouseY));
         var fx:Number = f.x, fy:Number = f.y;
         var mat:Matrix = new Matrix();
         mat.translate(-fx, -fy);
         mat.scale(m, m);
         mat.translate(r, r);
         bmd.fillRect(bmd.rect, 0x87BDF1);
         bmd.draw(source, mat, null, null, new Rectangle(0, 0, r * 2, r * 2), true);

         // Above the finger; beside it if that would leave the screen.
         var bx:Number = fx, by:Number = fy - GAP - r;
         if(by - r < Screen.top + 4)
         {
            by = Math.max(Screen.top + r + 4, fy);
            bx = fx < (Screen.left + Screen.right) / 2 ? fx + GAP + r : fx - GAP - r;
         }
         x = Math.max(Screen.left + r + 4, Math.min(Screen.right - r - 4, bx));
         y = Math.max(Screen.top + r + 4, Math.min(Screen.bottom - r - 4, by));
         visible = true;
      }
   }
}
