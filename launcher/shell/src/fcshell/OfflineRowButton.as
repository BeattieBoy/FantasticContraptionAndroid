package fcshell
{
   import fcshell.ui.IconButton;
   import fcshell.ui.UI;
   import flash.display.DisplayObjectContainer;
   import flash.events.MouseEvent;
   import flash.geom.Point;
   import flash.utils.clearTimeout;
   import flash.utils.setTimeout;

   /**
    * Download / delete button added next to an online level row's Play button.
    *   not saved: download arrow -> tap downloads
    *   saved:     green check    -> tap asks to delete (red bin for 3 s) -> tap again deletes
    */
   public class OfflineRowButton extends IconButton
   {
      private var levelId:int;
      private var author:String;
      private var toastLayer:DisplayObjectContainer;
      private var confirmTimer:uint;

      public function OfflineRowButton(levelId:int, author:String, toastLayer:DisplayObjectContainer)
      {
         super(OfflineLevels.has(levelId) ? SAVED : DOWNLOAD);
         this.levelId = levelId;
         this.author = author;
         this.toastLayer = toastLayer;
         name = "fcshellOffline";
         addEventListener(MouseEvent.CLICK, onTap);
         addEventListener(MouseEvent.MOUSE_DOWN, function(e:MouseEvent):void { e.stopPropagation(); });
      }

      /** Re-sync with storage (e.g. after deleting from the Offline Levels menu). */
      public function refresh() : void
      {
         if(icon == SAVED || icon == DOWNLOAD)
         {
            icon = OfflineLevels.has(levelId) ? SAVED : DOWNLOAD;
         }
      }

      private function onTap(e:MouseEvent) : void
      {
         e.stopPropagation();
         switch(icon)
         {
            case DOWNLOAD:
               icon = BUSY;
               OfflineLevels.download(levelId, author, function(ok:Boolean, msg:String):void
               {
                  icon = ok ? SAVED : DOWNLOAD;
                  say(msg);
               });
               break;
            case SAVED:
               icon = CONFIRM;
               say("Tap again to delete the offline copy");
               confirmTimer = setTimeout(function():void { if(icon == CONFIRM) icon = SAVED; }, 3000);
               break;
            case CONFIRM:
               clearTimeout(confirmTimer);
               OfflineLevels.remove(levelId);
               icon = DOWNLOAD;
               say("Offline copy deleted");
               break;
         }
      }

      private function say(msg:String) : void
      {
         if(stage == null)
         {
            return;
         }
         var p:Point = toastLayer.globalToLocal(localToGlobal(new Point(size + 8, 3)));
         UI.toast(toastLayer, msg, p.x, p.y);
      }
   }
}
