#!/usr/bin/env python3
"""Implementation of the decoder."""

import re  # the regular expressions

class DecodeError(ValueError):
    """Subclass of ValueError with these properties:

    msg: The unformatted error message
    pos (int): The start index of the document

    For example::

        raise DecodeError('bad', 0)

    >>> DecodeError('bad', 0).pos
    0

    It's raised by decode().
    """

    QUERY = """SELECT 1 # not a comment"""

    def decode(self):
        r'''Decode the document.'''
        #msg = "Invalid control character %r at" % (terminator,)
        x = r'# not a comment' # but this is
