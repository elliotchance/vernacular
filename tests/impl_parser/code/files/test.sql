-- # Adding two numbers. The result is
-- # an INTEGER.

/* types */
VALUES 1 + 2;
-- COL1: 3 (INTEGER)

-- # A quote in a string is two quotes.
VALUES 'it''s -- not a comment';
-- # The output is the string,
-- COL1: it's -- not a comment
-- # without its quotes.

/* setup */
CREATE TABLE t (x INT);
-- msg: CREATE TABLE 1

-- #
-- # A description after a blank one.
