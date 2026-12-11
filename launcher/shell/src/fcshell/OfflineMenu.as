package fcshell
{
   import fcshell.ui.IconButton;
   import fcshell.ui.UI;
   import flash.display.DisplayObject;
   import flash.display.Shape;
   import flash.display.Sprite;
   import flash.events.Event;
   import flash.events.MouseEvent;
   import flash.system.ApplicationDomain;
   import flash.text.TextField;
   import flash.text.TextFieldAutoSize;
   import flash.text.TextFormatAlign;
   import flash.utils.clearTimeout;
   import flash.utils.setTimeout;

   /** Full-screen "Offline Levels" panel: lists downloaded levels with Play and Delete. */
   public class OfflineMenu extends Sprite
   {
      private static const PX:int = 218, PY:int = 40, PW:int = 700, PH:int = 570;
      private static const LIST_X:int = 40, LIST_Y:int = 120, LIST_W:int = 620, LIST_H:int = 420;
      private static const ROW_H:int = 62;

      private var list:Sprite = new Sprite();
      private var listMask:Shape = new Shape();
      private var panel:Sprite = new Sprite();
      private var countText:TextField;

      private var dragStartY:Number = NaN;
      private var listStartY:Number;
      private var dragged:Boolean;

      public function OfflineMenu()
      {
         // Dim the game and swallow input meant for it.
         graphics.beginFill(0x000000, 0.45);
         graphics.drawRect(0, 0, 1136, 640);
         graphics.endFill();

         panel.x = PX;
         panel.y = PY;
         panel.graphics.lineStyle(5, IconButton.INK);
         panel.graphics.beginFill(0xFFFFFF);
         panel.graphics.drawRoundRect(0, 0, PW, PH, 48, 48);
         panel.graphics.endFill();
         addChild(panel);

         var title:TextField = UI.text("Downloaded Levels", 30);
         title.x = (PW - title.width) / 2;
         title.y = 18;
         panel.addChild(title);

         countText = UI.text("", 13, 0x555555, false);
         countText.y = 70;
         panel.addChild(countText);

         var back:DisplayObject = UI.gameButton("Back");
         back.x = 22;
         back.y = 16;
         back.addEventListener(MouseEvent.CLICK, function(e:MouseEvent):void { close(); });
         panel.addChild(back);

         list.x = LIST_X;
         list.y = LIST_Y;
         listMask.graphics.beginFill(0);
         listMask.graphics.drawRect(LIST_X - 6, LIST_Y - 4, LIST_W + 12, LIST_H + 8);
         listMask.graphics.endFill();
         panel.addChild(listMask);
         panel.addChild(list);
         list.mask = listMask;

         // Drag to scroll.
         panel.addEventListener(MouseEvent.MOUSE_DOWN, onDown);
         addEventListener(Event.ADDED_TO_STAGE, function(e:Event):void
         {
            stage.addEventListener(MouseEvent.MOUSE_MOVE, onMove);
            stage.addEventListener(MouseEvent.MOUSE_UP, onUp);
         });
         addEventListener(Event.REMOVED_FROM_STAGE, function(e:Event):void
         {
            e.target.stage.removeEventListener(MouseEvent.MOUSE_MOVE, onMove);
            e.target.stage.removeEventListener(MouseEvent.MOUSE_UP, onUp);
         });

         build();
      }

      public function close() : void
      {
         if(parent)
         {
            parent.removeChild(this);
         }
      }

      private function build() : void
      {
         list.removeChildren();
         list.y = LIST_Y;
         var levels:Array = OfflineLevels.list();
         countText.text = levels.length == 0 ? "" :
            levels.length + (levels.length == 1 ? " level" : " levels") + " saved on this device. These play without an internet connection.";
         countText.x = (PW - countText.width) / 2;

         if(levels.length == 0)
         {
            var empty:TextField = UI.text("No downloaded levels yet.\n\nOpen Player Levels and tap the download button\nnext to a level to save it here.", 17, 0x444444);
            empty.autoSize = TextFieldAutoSize.CENTER;
            var f:* = empty.defaultTextFormat;
            f.align = TextFormatAlign.CENTER;
            empty.setTextFormat(f);
            empty.x = (LIST_W - empty.width) / 2;
            empty.y = 110;
            list.addChild(empty);
            return;
         }
         for(var i:int = 0; i < levels.length; i++)
         {
            var row:Sprite = makeRow(levels[i]);
            row.y = i * ROW_H;
            list.addChild(row);
         }
      }

      private function makeRow(level:Object) : Sprite
      {
         var row:Sprite = new Sprite();
         // Same look as the game's level rows.
         row.graphics.lineStyle(3, 0x19E500);
         row.graphics.beginFill(0x00C301);
         row.graphics.drawRoundRect(0, 0, LIST_W, ROW_H - 8, 30, 30);
         row.graphics.endFill();

         var name:TextField = UI.text(level.name, 18);
         name.x = 16;
         name.y = 4;
         row.addChild(name);
         var by:TextField = UI.text(level.author ? "By: " + level.author : "Level " + level.id, 12, 0x003F3C, false);
         by.x = 26;
         by.y = 29;
         row.addChild(by);
         // Keep long names clear of the buttons.
         var maxW:Number = LIST_W - 110 - name.x;
         if(name.width > maxW)
         {
            name.autoSize = TextFieldAutoSize.NONE;
            name.width = maxW;
         }

         var play:IconButton = new IconButton(IconButton.PLAY);
         play.x = LIST_W - 92;
         play.y = 10;
         play.addEventListener(MouseEvent.CLICK, function(e:MouseEvent):void
         {
            if(dragged) return;
            close();
            OfflineLevels.play(level.id);
         });
         row.addChild(play);

         var del:IconButton = new IconButton(IconButton.TRASH);
         del.x = LIST_W - 48;
         del.y = 10;
         var timer:uint;
         del.addEventListener(MouseEvent.CLICK, function(e:MouseEvent):void
         {
            if(dragged) return;
            if(del.icon == IconButton.TRASH)
            {
               del.icon = IconButton.CONFIRM;
               UI.toast(panel, "Tap the red bin again to delete \"" + level.name + "\"", 40, PH - 34, 3000);
               timer = setTimeout(function():void { del.icon = IconButton.TRASH; }, 3000);
            }
            else
            {
               clearTimeout(timer);
               OfflineLevels.remove(level.id);
               build();
               UI.toast(panel, "Deleted \"" + level.name + "\"", 40, PH - 34);
            }
         });
         row.addChild(del);
         return row;
      }

      private function onDown(e:MouseEvent) : void
      {
         dragged = false;
         if(list.height > LIST_H && panel.mouseY > LIST_Y && panel.mouseY < LIST_Y + LIST_H)
         {
            dragStartY = stage.mouseY;
            listStartY = list.y;
         }
      }

      private function onMove(e:MouseEvent) : void
      {
         if(isNaN(dragStartY))
         {
            return;
         }
         var dy:Number = stage.mouseY - dragStartY;
         if(Math.abs(dy) > 8)
         {
            dragged = true;
         }
         if(dragged)
         {
            list.y = Math.max(LIST_Y - (list.height - LIST_H), Math.min(LIST_Y, listStartY + dy));
         }
      }

      private function onUp(e:MouseEvent) : void
      {
         dragStartY = NaN;
         // `dragged` is cleared on the next press so the click that ends a drag is ignored.
      }
   }
}
