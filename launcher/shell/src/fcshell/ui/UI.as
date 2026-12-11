package fcshell.ui
{
   import fcshell.GameHost;
   import fcshell.GameProfile;
   import fcshell.Log;
   import flash.display.DisplayObject;
   import flash.display.DisplayObjectContainer;
   import flash.display.MovieClip;
   import flash.display.Sprite;
   import flash.system.ApplicationDomain;
   import flash.text.Font;
   import flash.text.FontType;
   import flash.text.engine.ElementFormat;
   import flash.text.engine.FontDescription;
   import flash.text.engine.FontLookup;
   import flash.text.engine.FontPosture;
   import flash.text.engine.FontWeight;
   import flash.text.engine.TextBlock;
   import flash.text.engine.TextElement;
   import flash.text.engine.TextLine;
   import flash.text.TextField;
   import flash.text.TextFieldAutoSize;
   import flash.text.TextFormat;
   import flash.utils.clearTimeout;
   import flash.utils.setTimeout;

   public class UI
   {
      /** The game the font check below was done for (this class can outlive a game). */
      private static var fontCheckedFor:GameProfile;
      private static var fontIsCFF:Boolean = false;

      /** The game's own embedded font (GameProfile.fontName), registering it if the game didn't. */
      public static function get GAME_FONT() : String
      {
         var p:GameProfile = GameHost.profile;
         if(p == null)
         {
            return null;   // launcher: no game loaded, so no game font
         }
         if(fontCheckedFor !== p)
         {
            fontCheckedFor = p;
            if(findFont(p.fontName) == null)
            {
               try
               {
                  Font.registerFont(GameHost.domain.getDefinition(p.fontClass) as Class);
                  Log.write("registered game font " + p.fontName);
               }
               catch(e:Error)
               {
                  Log.write("could not register game font: " + e.message);
               }
            }
            var gf:Font = findFont(p.fontName);
            // CFF fonts (FC2) can only be drawn by the Flash Text Engine, not TextField.
            fontIsCFF = gf != null && gf.fontType == FontType.EMBEDDED_CFF;
         }
         return p.fontName;
      }

      private static function findFont(name:String) : Font
      {
         for each(var f:Font in Font.enumerateFonts(false))
         {
            if(f.fontName == name)
            {
               return f;
            }
         }
         return null;
      }

      /** A single line in the game's font, as a TextField or (CFF fonts) a Flash Text Engine line. */
      public static function heading(s:String, size:int, color:uint = 0) : DisplayObject
      {
         var font:String = GAME_FONT;
         if(font == null)
         {
            return text(s, size, color, false, true);
         }
         if(!fontIsCFF)
         {
            return text(s, size, color);
         }
         var fd:FontDescription = new FontDescription(font, FontWeight.NORMAL, FontPosture.NORMAL, FontLookup.EMBEDDED_CFF);
         var block:TextBlock = new TextBlock(new TextElement(s, new ElementFormat(fd, size, color)));
         var line:TextLine = block.createTextLine(null, 4000);
         var holder:Sprite = new Sprite();
         holder.mouseEnabled = holder.mouseChildren = false;
         if(line)
         {
            line.y = line.ascent + 2;
            holder.addChild(line);
            // Match TextField metrics (a little padding below the baseline).
            holder.graphics.beginFill(0, 0);
            holder.graphics.drawRect(0, 0, line.width + 4, line.ascent + line.descent + 4);
            holder.graphics.endFill();
         }
         return holder;
      }

      public static function text(s:String, size:int, color:uint = 0, gameFont:Boolean = true, bold:Boolean = false) : TextField
      {
         var t:TextField = new TextField();
         var font:String = gameFont ? GAME_FONT : null;
         var f:TextFormat = new TextFormat(font || "_sans", size, color, bold || (gameFont && font == null));
         t.defaultTextFormat = f;
         t.embedFonts = font != null;
         t.selectable = false;
         t.mouseEnabled = false;
         t.autoSize = TextFieldAutoSize.LEFT;
         t.text = s;
         return t;
      }

      /**
       * The game's own blue menu button (GenericButton). Its built-in label field only embeds
       * the letters the game's own labels use, so the label is redrawn in the game's full
       * embedded font at the same size, colour and place (any text works, e.g. "Quit").
       */
      public static function gameButton(label:String) : DisplayObject
      {
         try
         {
            var cls:Class = GameHost.domain.getDefinition("GenericButton") as Class;
            var b:Object = new cls();
            var field:TextField = b.text as TextField;
            field.text = label;                 // keeps the button's own sizing logic happy
            field.mouseEnabled = false;
            var fmt:TextFormat = field.getTextFormat();
            var own:DisplayObject = heading(label, int(fmt.size) || 18, uint(fmt.color));
            own.x = field.x + (field.width - own.width) / 2;
            own.y = field.y + (field.height - own.height) / 2;
            field.visible = false;
            DisplayObjectContainer(b).addChild(own);
            return b as DisplayObject;
         }
         catch(e:Error)
         {
            Log.write("GenericButton unavailable: " + e.message);
         }
         return new PillButton(label, 118, 42);
      }

      /** Short message bubble; replaces any previous toast in the same parent. */
      public static function toast(parent:DisplayObjectContainer, msg:String, x:Number, y:Number, ms:int = 2200) : void
      {
         var old:MovieClip = parent.getChildByName("fcshellToast") as MovieClip;
         if(old)
         {
            clearTimeout(int(old["timer"]));
            parent.removeChild(old);
         }
         var b:MovieClip = new MovieClip();   // dynamic: holds its timer id
         b.name = "fcshellToast";
         b.mouseEnabled = b.mouseChildren = false;
         var t:TextField = text(msg, 14, 0xFFFFFF, false, true);
         t.x = 10;
         t.y = 5;
         b.graphics.beginFill(0x1B2F8F, 0.92);
         b.graphics.drawRoundRect(0, 0, t.width + 20, t.height + 10, 14, 14);
         b.graphics.endFill();
         b.addChild(t);
         b.x = Math.min(x, 1136 - b.width - 6);
         b.y = y;
         parent.addChild(b);
         b["timer"] = setTimeout(function():void
         {
            if(b.parent)
            {
               b.parent.removeChild(b);
            }
         }, ms);
      }
   }
}
