import sys, os
root = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
sys.path.append(os.path.join(root, "..", "library", "tools"))
from machine import *
def new(seed=1): return Machine(os.path.join(root, "plumb.bin"), os.path.join(root, "build", "game.sym"), seed)
