import json,sys,unittest,subprocess
from pathlib import Path
class AppleTests(unittest.TestCase):
 @unittest.skipUnless(sys.platform=='darwin','Requires Apple Security.framework/macOS SDK')
 def test_real_apple_verifier(self):
  import tempfile
  root=Path(__file__).parents[1]
  with tempfile.TemporaryDirectory() as tmp:
   binary=Path(tmp)/'verify'
   subprocess.run(['xcrun','--sdk','macosx','clang++','-std=c++20','-fobjc-arc','-Isrc','tests/license_signature_apple_test.mm','-framework','Foundation','-framework','Security','-o',str(binary)],cwd=root,check=True)
   subprocess.run([str(binary),str(root/'tests/license_signature_fixtures.json')],check=True)
if __name__=='__main__':unittest.main()
