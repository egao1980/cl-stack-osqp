# Make OSQP print nothing unless its `verbose` setting is on (#2).
# Usage: cmake -DSRC=<unpacked OSQP source> -P scripts/quiet-osqp.cmake
# Called by build-osqp.sh and build-osqp.ps1 after they checked the archive.
#
# OSQP 1.0.0 prints on the C stdout, whatever `verbose` says, a line when
# polishing had nothing to do and a line for each refused call. A program that
# speaks a protocol on its stdout breaks on them. Nothing is lost: the polish
# status and the error flag say the same.
#
# Each replacement has to match exactly once, else the build stops: look at the
# source again when the pinned release changes.
if(NOT SRC)
  message(FATAL_ERROR "quiet-osqp.cmake: -DSRC=<OSQP source> is missing")
endif()

set(NOTICE "/* Modified by cl-stack-osqp (scripts/quiet-osqp.cmake): prints only when verbose. */\n")

function(replace_once FILE OLD NEW)
  file(READ "${SRC}/${FILE}" TEXT)
  string(REPLACE "\r\n" "\n" TEXT "${TEXT}")
  string(FIND "${TEXT}" "${OLD}" FIRST)
  string(FIND "${TEXT}" "${OLD}" LAST REVERSE)
  if(FIRST EQUAL -1 OR NOT FIRST EQUAL LAST)
    message(FATAL_ERROR "quiet-osqp.cmake: ${FILE} does not have exactly one: ${OLD}")
  endif()
  string(REPLACE "${OLD}" "${NEW}" TEXT "${TEXT}")
  string(FIND "${TEXT}" "${NOTICE}" MARKED)
  if(MARKED EQUAL -1)
    set(TEXT "${NOTICE}${TEXT}")
  endif()
  file(WRITE "${SRC}/${FILE}" "${TEXT}")
endfunction()

# The polishing line: only when verbose.
replace_once(src/polish.c
  "    c_print(\"Polishing not needed"
  "    if (settings->verbose) c_print(\"Polishing not needed")

# Error lines: never. The first two are osqp_error's, the last is c_eprint, all
# the others.
replace_once(src/error.c "    c_print(\"ERROR in %s: %s" "    c_eprint(\"ERROR in %s: %s")
replace_once(src/error.c "    c_print(\"ERROR in %s (%s:%" "    c_eprint(\"ERROR in %s (%s:%")
replace_once(include/private/printing.h
  "# define c_print printf\n"
  "# define c_print printf\n# undef c_eprint\n# define c_eprint(...) ((void)0)\n")
message(STATUS "OSQP prints only when verbose")
