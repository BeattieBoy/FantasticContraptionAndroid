package fcshell.ui
{
   import flash.display.GradientType;
   import flash.display.Sprite;
   import flash.geom.Matrix;
   import flash.display.DisplayObject;

   /** Wide blue button in the style of the game's menu buttons, with any label (full font). */
   public class PillButton extends Sprite
   {
      private var label:DisplayObject;
      private var w:int, h:int;
      private var _enabled:Boolean = true;

      public function PillButton(text:String, width:int = 230, height:int = 46)
      {
         w = width;
         h = height;
         buttonMode = true;
         mouseChildren = false;
         this.text = text;
      }

      public function set text(s:String) : void
      {
         if(label)
         {
            removeChild(label);
         }
         label = UI.heading(s, 19, 0x0E1F55);
         addChild(label);
         draw();
      }

      public function set enabled(v:Boolean) : void
      {
         _enabled = v;
         mouseEnabled = v;
         alpha = v ? 1 : 0.5;
      }

      private function draw() : void
      {
         graphics.clear();
         var m:Matrix = new Matrix();
         m.createGradientBox(w, h, Math.PI / 2);
         graphics.lineStyle(2.5, 0x2A3F8F);
         graphics.beginGradientFill(GradientType.LINEAR, [0xBFE6FF, 0x5FB0F2, 0x3D8EE0], [1, 1, 1], [0, 120, 255], m);
         graphics.drawRoundRect(0, 0, w, h, h, h);
         graphics.endFill();
         graphics.lineStyle();
         graphics.beginFill(0xFFFFFF, 0.45);   // gloss
         graphics.drawRoundRect(h * 0.35, 3, w - h * 0.7, h * 0.32, h * 0.3, h * 0.3);
         graphics.endFill();
         label.x = (w - label.width) / 2;
         label.y = (h - label.height) / 2 + 1;
      }
   }
}
