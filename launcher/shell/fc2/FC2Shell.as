package
{
   import fcshell.GameProfile;
   import fcshell.ShellBase;

   /**
    * Fantastic Contraption 2 entry point (packaged as FantasticContraption2.swf).
    * FC2's root waits for ADDED_TO_STAGE before touching the stage, so unlike FC1 it
    * needs no constructor hook.
    */
   [SWF(width="1136", height="640", backgroundColor="#87bdf1", frameRate="35")]
   public class FC2Shell extends ShellBase
   {
      public function FC2Shell()
      {
         super(GameProfile.fc2());
      }
   }
}
