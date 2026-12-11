package fcshell
{
   import flash.display.DisplayObject;
   import flash.display.Stage;
   import flash.display.StageAlign;
   import flash.display.StageScaleMode;
   import flash.events.Event;
   import flash.events.EventDispatcher;

   /**
    * Fits the 1136x640 layout both games were made for to the device's screen without
    * distorting it: the app's root is scaled uniformly until it fills the screen's height
    * (or its width, on screens narrower than 16:9) and centred. On a wider phone the strips
    * left and right of the 1136x640 area are still on screen: `left` and `right` give the
    * visible edges in layout (game) coordinates, so the shell can draw there and move its
    * buttons out to the real screen edges.
    *
    * The stage is not scaled by AIR (noScale), so stage coordinates (stageX, stage.mouseX)
    * are device pixels: convert with globalToLocal, or with `scale` for distances.
    *
    * Listen to `events` for Event.RESIZE (rotation, window resize).
    */
   public class Screen
   {
      public static const W:int = 1136;
      public static const H:int = 640;

      /** Layout units -> device pixels. */
      public static var scale:Number = 1;
      /** Visible area in layout coordinates (0, 0, W, H when the screen is exactly 16:9). */
      public static var left:Number = 0;
      public static var right:Number = W;
      public static var top:Number = 0;
      public static var bottom:Number = H;
      public static const events:EventDispatcher = new EventDispatcher();

      private static var stage:Stage;
      private static var root:DisplayObject;

      /** `appRoot` is the launcher's root sprite: everything else is inside it. */
      public static function init(appRoot:DisplayObject) : void
      {
         root = appRoot;
         stage = appRoot.stage;
         stage.scaleMode = StageScaleMode.NO_SCALE;
         stage.align = StageAlign.TOP_LEFT;
         stage.addEventListener(Event.RESIZE, fit);
         fit();
      }

      /** The visible width beyond the 1136 layout on each side (0 when there is none). */
      public static function get sideMargin() : Number
      {
         return -left;
      }

      private static function fit(e:Event = null) : void
      {
         var sw:Number = stage.stageWidth, sh:Number = stage.stageHeight;
         if(sw <= 0 || sh <= 0)
         {
            return;
         }
         var s:Number = Math.min(sw / W, sh / H);
         var ox:Number = (sw - W * s) / 2, oy:Number = (sh - H * s) / 2;
         if(s == scale && root.x == ox && root.y == oy)
         {
            return;
         }
         scale = s;
         root.scaleX = root.scaleY = s;
         root.x = ox;
         root.y = oy;
         left = -ox / s;
         right = W + ox / s;
         top = -oy / s;
         bottom = H + oy / s;
         Log.write("screen: " + sw + "x" + sh + " scale " + s.toFixed(3) + " visible x " + left.toFixed(0) + ".." + right.toFixed(0));
         events.dispatchEvent(new Event(Event.RESIZE));
      }
   }
}
