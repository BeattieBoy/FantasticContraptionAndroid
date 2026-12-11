package contraption
{
   import flash.display.MovieClip;

   /**
    * Compile-time stand-in for the name of FC1's root class, so FC1Root can extend it.
    * It is linked as an *external* library and never included in any build: at runtime the
    * real class comes from the player's own game file. Contains no game code.
    */
   public class Contraption extends MovieClip
   {
      public static var instance:*;
      protected static var LAWS_FONT:Class;

      public function Contraption()
      {
         super();
      }
   }
}
