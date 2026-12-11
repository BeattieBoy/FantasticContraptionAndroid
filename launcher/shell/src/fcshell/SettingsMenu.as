package fcshell
{
   import fcshell.ui.IconButton;
   import fcshell.ui.PillButton;
   import fcshell.ui.UI;
   import flash.display.DisplayObject;
   import flash.display.Shape;
   import flash.display.Sprite;
   import flash.events.MouseEvent;
   import flash.text.TextField;
   import flash.text.TextFieldAutoSize;

   /** Settings panel: connection snapping, toolbar size, zoom bubble, full screen. Changes apply immediately. */
   public class SettingsMenu extends Sprite
   {
      private static const PX:int = 218, PY:int = 40, PW:int = 700, PH:int = 570;
      private var panel:Sprite = new Sprite();
      private var steppers:Array = [];

      public function SettingsMenu()
      {
         graphics.beginFill(0x000000, 0.45);
         graphics.drawRect(Screen.left, Screen.top, Screen.right - Screen.left, Screen.bottom - Screen.top);
         graphics.endFill();

         panel.x = PX;
         panel.y = PY;
         panel.graphics.lineStyle(5, IconButton.INK);
         panel.graphics.beginFill(0xFFFFFF);
         panel.graphics.drawRoundRect(0, 0, PW, PH, 48, 48);
         panel.graphics.endFill();
         addChild(panel);

         var title:DisplayObject = UI.heading("Settings", 30);
         title.x = (PW - title.width) / 2;
         title.y = 18;
         panel.addChild(title);

         var back:DisplayObject = UI.gameButton("Back");
         back.x = 22;
         back.y = 16;
         back.addEventListener(MouseEvent.CLICK, function(e:MouseEvent):void { close(); });
         panel.addChild(back);

         row(84, "Connection snapping",
            "How close a rod end or wheel must be to a joint to connect. Also makes parts easier to grab, move and delete.",
            Settings.SNAP_STEPS, function(v:Number):String { return v == 1 ? "Normal" : v + "x"; },
            function():Number { return Settings.snap; }, function(v:Number):void { Settings.snap = v; });
         row(166, "Toolbar size",
            "Size of the in-level toolbar: Start, the building tools and the zoom buttons.",
            Settings.UI_STEPS, function(v:Number):String { return Math.round(v * 100) + "%"; },
            function():Number { return Settings.uiScale; }, function(v:Number):void { Settings.uiScale = v; });
         row(248, "Zoom bubble",
            "While you touch a level, shows a magnified view of what's under your finger.",
            Settings.BUBBLE_STEPS, function(v:Number):String { return v == 0 ? "Off" : v + "x"; },
            function():Number { return Settings.bubble; }, function(v:Number):void { Settings.bubble = v; });
         row(330, "Bubble size",
            "How big the zoom bubble is on screen.",
            Settings.BUBBLE_SIZE_STEPS, function(v:Number):String { return Math.round(v * 100) + "%"; },
            function():Number { return Settings.bubbleSize; }, function(v:Number):void { Settings.bubbleSize = v; });
         row(412, "Full screen",
            "On wide phones, levels fill the whole screen. Off: the game's original 16:9 picture, with bars at the sides.",
            Settings.FULL_SCREEN_STEPS, function(v:Number):String { return v == 1 ? "On" : "Off"; },
            function():Number { return Settings.fullScreen ? 1 : 0; }, function(v:Number):void { Settings.fullScreen = v == 1; });

         var reset:PillButton = new PillButton("Reset to defaults", 230);
         reset.x = (PW - 230) / 2;
         reset.y = PH - 72;
         reset.addEventListener(MouseEvent.CLICK, function(e:MouseEvent):void
         {
            Settings.reset();
            for each(var f:Function in steppers) f();
         });
         panel.addChild(reset);
      }

      public function close() : void
      {
         if(parent)
         {
            parent.removeChild(this);
         }
      }

      private function row(y:int, heading:String, body:String, steps:Array, format:Function, get:Function, set:Function) : void
      {
         var h:DisplayObject = UI.heading(heading, 22);
         h.x = 40;
         h.y = y;
         panel.addChild(h);
         var t:TextField = UI.text(body, 14, 0x333333, false);
         t.autoSize = TextFieldAutoSize.LEFT;
         t.wordWrap = true;
         t.width = 390;
         t.x = 42;
         t.y = y + 34;
         panel.addChild(t);

         // [<]  value  [>]
         var holder:Sprite = new Sprite();
         holder.x = PW - 40 - 220;
         holder.y = y + 30;
         panel.addChild(holder);
         var value:DisplayObject;
         var left:Sprite = arrow(false), right:Sprite = arrow(true);
         right.x = 220 - 48;
         holder.addChild(left);
         holder.addChild(right);
         var refresh:Function = function():void
         {
            if(value) holder.removeChild(value);
            value = UI.heading(format(get()), 22, 0x0E1F55);
            value.x = 110 - value.width / 2;
            value.y = 24 - value.height / 2;
            holder.addChild(value);
            var i:int = steps.indexOf(get());
            left.alpha = i > 0 ? 1 : 0.35;
            right.alpha = i < steps.length - 1 ? 1 : 0.35;
         };
         left.addEventListener(MouseEvent.CLICK, function(e:MouseEvent):void
         {
            var i:int = steps.indexOf(get());
            if(i > 0) { set(steps[i - 1]); refresh(); }
         });
         right.addEventListener(MouseEvent.CLICK, function(e:MouseEvent):void
         {
            var i:int = steps.indexOf(get());
            if(i < steps.length - 1) { set(steps[i + 1]); refresh(); }
         });
         refresh();
         steppers.push(refresh);
      }

      private function arrow(pointsRight:Boolean) : Sprite
      {
         var s:Sprite = new Sprite();
         s.buttonMode = true;
         s.mouseChildren = false;
         s.graphics.beginFill(0, 0);
         s.graphics.drawRect(-8, -8, 64, 64);           // finger-sized hit area
         s.graphics.endFill();
         s.graphics.lineStyle(3, IconButton.INK);
         s.graphics.beginFill(IconButton.FILL);
         s.graphics.drawCircle(24, 24, 22);
         s.graphics.endFill();
         s.graphics.lineStyle();
         s.graphics.beginFill(IconButton.INK);
         if(pointsRight)
         {
            s.graphics.moveTo(18, 12); s.graphics.lineTo(34, 24); s.graphics.lineTo(18, 36);
         }
         else
         {
            s.graphics.moveTo(30, 12); s.graphics.lineTo(14, 24); s.graphics.lineTo(30, 36);
         }
         s.graphics.endFill();
         return s;
      }
   }
}
