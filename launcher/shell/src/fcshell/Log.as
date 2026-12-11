package fcshell
{
   import flash.filesystem.File;
   import flash.filesystem.FileMode;
   import flash.filesystem.FileStream;

   /** Appends to fcshell.log in the app's storage directory (and trace()). */
   public class Log
   {
      public static function write(msg:String) : void
      {
         trace("[fcshell] " + msg);
         try
         {
            var fs:FileStream = new FileStream();
            fs.open(File.applicationStorageDirectory.resolvePath("fcshell.log"), FileMode.APPEND);
            fs.writeUTFBytes(new Date().toString() + "  " + msg + "\n");
            fs.close();
         }
         catch(e:Error)
         {
         }
      }
   }
}
