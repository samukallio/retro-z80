import sys, os
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from machine import *
root = os.path.join(HERE, "..")
def new(seed=1): return Machine(os.path.join(root, "plumb.bin"), os.path.join(root, "build", "game.sym"), seed)
