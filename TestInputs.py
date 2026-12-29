"""Checks for build input equivalence and transient API failures."""
import io
import unittest
from unittest.mock import patch
from urllib.error import HTTPError
import BuildInputs as B
import Resolve as R

def tree(side=0):
    files = {k:v[side] for k,v in B.CI_ONLY.items()}
    files.update({'Prepare.py':'c'*40, 'Desktop.iss':'d'*40, 'logo.png':'b'*40})
    return dict(truncated=False, tree=[dict(type='blob',path=k,mode='100644',sha=v)
                                      for k,v in files.items()])

class Inputs(unittest.TestCase):
    def test_reviewed_changes_only(self):
        old, new = tree(0), tree(1)
        new['tree'].append(dict(path='Delivery.py',type='blob',mode='100644',sha='e'*40))
        with patch.object(R,'api',side_effect=[new,old]):
            self.assertTrue(R.same_inputs('a'*40,'b'*40))
        for i in range(len(old['tree'])):
            other = tree()
            other['tree'][i]['sha']='1'*40
            self.assertNotEqual(B.product_files(other),B.product_files(new))
        new['tree'].append(dict(path='extra.patch', type='blob', mode='100644', sha='1'*40))
        self.assertNotEqual(B.product_files(old), B.product_files(new))

    def test_incomplete_or_unexpected_source(self):
        for data in [dict(tree=[]), dict(tree=[],truncated=False), dict(tree(),truncated=True)]:
            self.assertRaises(ValueError,B.product_files,data)
        for key, val in [('type','commit'), ('mode','120000'), ('sha','')]:
            data=tree()
            data['tree'][0][key]=val
            self.assertRaises(ValueError,B.product_files,data)

    def test_retry_read(self):
        with patch.object(R.time,'sleep') as sleep, patch.object(R,'urlopen',side_effect=[
                TimeoutError(),HTTPError('',503,'',{'Retry-After':'9'},None),io.BytesIO(b'[]')]):
            self.assertEqual(R.api('example/tag'), [])
            self.assertEqual([c.args[0] for c in sleep.call_args_list], [2,9])
        for code in [401,403,404,422,429]:
            with patch.object(R,'urlopen',side_effect=HTTPError('',code,'',{'Retry-After':'120'},None)) as m:
                self.assertRaises(HTTPError,R.api,'example/tag')
                m.assert_called_once()
