package fcshell
{
   import fcshell.ui.IconButton;
   import fcshell.ui.PillButton;
   import fcshell.ui.UI;
   import flash.display.DisplayObject;
   import flash.display.Sprite;
   import flash.events.MouseEvent;
   import flash.text.TextField;
   import flash.text.TextFieldAutoSize;

   /** Small yes/cancel panel over the game. */
   public class ConfirmPanel extends Sprite
   {
      public function ConfirmPanel(title:String, body:String, yesLabel:String, onYes:Function)
      {
         graphics.beginFill(0x000000, 0.45);
         graphics.drawRect(Screen.left, Screen.top, Screen.right - Screen.left, Screen.bottom - Screen.top);
         graphics.endFill();
         var box:Sprite = new Sprite();
         box.x = 268;
         box.y = 160;
         box.graphics.lineStyle(5, IconButton.INK);
         box.graphics.beginFill(0xFFFFFF);
         box.graphics.drawRoundRect(0, 0, 600, 300, 44, 44);
         box.graphics.endFill();
         addChild(box);
         var t:DisplayObject = UI.heading(title, 28);
         t.x = (600 - t.width) / 2;
         t.y = 28;
         box.addChild(t);
         var b:TextField = UI.text(body, 16, 0x333333, false);
         b.wordWrap = true;
         b.autoSize = TextFieldAutoSize.LEFT;
         b.width = 520;
         b.x = 40;
         b.y = 90;
         box.addChild(b);
         var yes:PillButton = new PillButton(yesLabel, 220);
         yes.name = "confirmYes";
         yes.x = 60;
         yes.y = 214;
         box.addChild(yes);
         var no:PillButton = new PillButton("Cancel", 220);
         no.x = 320;
         no.y = 214;
         box.addChild(no);
         yes.addEventListener(MouseEvent.CLICK, function(e:MouseEvent):void { close(); onYes(); });
         no.addEventListener(MouseEvent.CLICK, function(e:MouseEvent):void { close(); });
      }

      public function close() : void
      {
         if(parent) parent.removeChild(this);
      }
   }
}
