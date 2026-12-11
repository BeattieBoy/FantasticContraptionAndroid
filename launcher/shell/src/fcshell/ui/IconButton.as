package fcshell.ui
{
   import flash.display.Graphics;
   import flash.display.Sprite;

   /** 33x33 square button drawn to match the game's small Play/Link buttons. */
   public class IconButton extends Sprite
   {
      public static const FILL:uint = 0x87BDF1;
      public static const INK:uint = 0x2450FF;
      public static const SAVED_FILL:uint = 0x9BEA7F;
      public static const SAVED_INK:uint = 0x0A7A00;
      public static const DANGER_FILL:uint = 0xFF9C9C;
      public static const DANGER_INK:uint = 0xD01010;

      public static const DOWNLOAD:String = "download";
      public static const SAVED:String = "saved";
      public static const TRASH:String = "trash";
      public static const CONFIRM:String = "confirm";   // red bin: tap again to delete
      public static const PLAY:String = "play";
      public static const BUSY:String = "busy";
      public static const GEAR:String = "gear";
      public static const UNDO:String = "undo";
      public static const REDO:String = "redo";

      private var _icon:String;
      public var size:int;

      public function IconButton(icon:String, size:int = 33)
      {
         this.size = size;
         buttonMode = true;
         mouseChildren = false;
         this.icon = icon;
      }

      public function get icon() : String
      {
         return _icon;
      }

      public function set icon(v:String) : void
      {
         _icon = v;
         draw();
      }

      private function draw() : void
      {
         var fill:uint = FILL, ink:uint = INK;
         if(_icon == SAVED)
         {
            fill = SAVED_FILL; ink = SAVED_INK;
         }
         else if(_icon == CONFIRM)
         {
            fill = DANGER_FILL; ink = DANGER_INK;
         }
         var g:Graphics = graphics;
         var s:Number = size / 33;
         g.clear();
         // Generous invisible hit area for fingers.
         g.beginFill(0, 0);
         g.drawRect(-6 * s, -6 * s, size + 12 * s, size + 12 * s);
         g.endFill();
         g.lineStyle(3 * s, ink);
         g.beginFill(fill);
         g.drawRoundRect(1.5 * s, 1.5 * s, size - 3 * s, size - 3 * s, 9 * s, 9 * s);
         g.endFill();
         g.lineStyle();

         switch(_icon)
         {
            case DOWNLOAD:   // arrow into a tray
               g.beginFill(ink);
               g.drawRect(14 * s, 7 * s, 5 * s, 9 * s);
               g.moveTo(9 * s, 15 * s); g.lineTo(24 * s, 15 * s); g.lineTo(16.5 * s, 22 * s); g.lineTo(9 * s, 15 * s);
               g.endFill();
               g.lineStyle(3 * s, ink, 1, false, "normal", "square");
               g.moveTo(8 * s, 22 * s); g.lineTo(8 * s, 26 * s); g.lineTo(25 * s, 26 * s); g.lineTo(25 * s, 22 * s);
               break;
            case SAVED:      // check mark
               g.lineStyle(4 * s, ink, 1, false, "normal", "round", "round");
               g.moveTo(9 * s, 17 * s); g.lineTo(14.5 * s, 23 * s); g.lineTo(25 * s, 10 * s);
               break;
            case TRASH:
            case CONFIRM:    // bin
               g.beginFill(ink);
               g.drawRect(9 * s, 9 * s, 15 * s, 3 * s);
               g.drawRect(14 * s, 6.5 * s, 5 * s, 2.5 * s);
               g.moveTo(10.5 * s, 13 * s); g.lineTo(22.5 * s, 13 * s); g.lineTo(21.5 * s, 26 * s); g.lineTo(11.5 * s, 26 * s); g.lineTo(10.5 * s, 13 * s);
               g.endFill();
               g.lineStyle(1.5 * s, fill);
               g.moveTo(14 * s, 15.5 * s); g.lineTo(14.3 * s, 23.5 * s);
               g.moveTo(16.5 * s, 15.5 * s); g.lineTo(16.5 * s, 23.5 * s);
               g.moveTo(19 * s, 15.5 * s); g.lineTo(18.7 * s, 23.5 * s);
               break;
            case PLAY:       // triangle, like the game's play button
               g.beginFill(ink);
               g.moveTo(11 * s, 7 * s); g.lineTo(26 * s, 16.5 * s); g.lineTo(11 * s, 26 * s); g.lineTo(11 * s, 7 * s);
               g.endFill();
               break;
            case UNDO:       // curved arrow pointing left
            case REDO:       // ... and right (mirrored)
               var f:Number = _icon == UNDO ? 1 : -1;
               var cx0:Number = 16.5 * s;
               g.lineStyle(3.2 * s, ink, 1, false, "normal", "round");
               g.moveTo(cx0 - f * 6 * s, 13 * s);
               g.lineTo(cx0 + f * 3 * s, 13 * s);
               g.curveTo(cx0 + f * 10 * s, 13 * s, cx0 + f * 10 * s, 19 * s);
               g.curveTo(cx0 + f * 10 * s, 25 * s, cx0 + f * 3 * s, 25 * s);
               g.lineTo(cx0 - f * 2 * s, 25 * s);
               g.lineStyle();
               g.beginFill(ink);
               g.moveTo(cx0 - f * 11 * s, 13 * s);
               g.lineTo(cx0 - f * 4 * s, 7 * s);
               g.lineTo(cx0 - f * 4 * s, 19 * s);
               g.lineTo(cx0 - f * 11 * s, 13 * s);
               g.endFill();
               break;
            case GEAR:       // cog
               // One outline (overlapping shapes in one fill cancel out and leave holes):
               // 8 teeth, each a trapezoid from the body (radius 9) out to radius 13,
               // with the body's edge between them.
               g.beginFill(ink);
               var gc:Number = 16.5 * s, rIn:Number = 9 * s, rOut:Number = 13 * s;
               var period:Number = Math.PI / 4, root:Number = 0.27, tip:Number = 0.18;
               for(var k:int = 0; k < 8; k++)
               {
                  var a:Number = k * period;
                  var pts:Array = [[rIn, a - root], [rOut, a - tip], [rOut, a + tip], [rIn, a + root], [rIn, a + period / 2]];
                  for(var p:int = 0; p < pts.length; p++)
                  {
                     var px:Number = gc + Math.cos(pts[p][1]) * pts[p][0], py:Number = gc + Math.sin(pts[p][1]) * pts[p][0];
                     if(k == 0 && p == 0) g.moveTo(px, py);
                     else g.lineTo(px, py);
                  }
               }
               g.endFill();
               g.beginFill(fill);
               g.drawCircle(16.5 * s, 16.5 * s, 4 * s);
               g.endFill();
               break;
            case BUSY:       // three dots
               g.beginFill(ink);
               g.drawCircle(10 * s, 16.5 * s, 2.5 * s);
               g.drawCircle(16.5 * s, 16.5 * s, 2.5 * s);
               g.drawCircle(23 * s, 16.5 * s, 2.5 * s);
               g.endFill();
               break;
         }
      }
   }
}
