package fcshell.fc1
{
   import contraption.Contraption;
   import flash.display.DisplayObjectContainer;

   /**
    * FC1's root class needs the stage at the very start of its constructor, which a SWF
    * created by a Loader doesn't have yet. This subclass of the game's own root class (taken
    * from the player's game file at runtime) adds itself to the display list *before* running
    * the game's constructor, so `stage` is valid when the game needs it.
    * Only referenced after the game file is loaded (its base class must exist by then).
    */
   public class FC1Root extends Contraption
   {
      public static var parentForNext:DisplayObjectContainer;

      public function FC1Root()
      {
         parentForNext.addChildAt(this, 0);
         super();
      }
   }
}
