execute_process(
  COMMAND "${REPLAY}" "${EXAMPLES}/example.dbc" "${EXAMPLES}/replay.log"
  WORKING_DIRECTORY "${EXAMPLES}/.."
  RESULT_VARIABLE result
  OUTPUT_VARIABLE output
  ERROR_VARIABLE errors
  TIMEOUT 3
)
set(expected "0 003 GPSAltitude.GPSAltitude=-2\n500 003 GPSAltitude.GPSAltitude=5\n500 007 PowerState.PowerState=2\n")
if(NOT result STREQUAL "0" OR NOT output STREQUAL expected OR NOT errors STREQUAL "")
  message(FATAL_ERROR "Replay exit=${result}\nExpected:\n${expected}\nActual:\n${output}\nStderr:\n${errors}")
endif()

execute_process(
  COMMAND "${REPLAY}" "${EXAMPLES}/example.dbc" -
  INPUT_FILE "${EXAMPLES}/replay.log"
  RESULT_VARIABLE result
  OUTPUT_VARIABLE output
  ERROR_VARIABLE errors
  TIMEOUT 3
)
if(NOT result STREQUAL "0" OR NOT output STREQUAL expected OR NOT errors STREQUAL "")
  message(FATAL_ERROR "Replay from stdin exit=${result}\nExpected:\n${expected}\nActual:\n${output}\nStderr:\n${errors}")
endif()

string(ASCII 239 187 191 utf8_bom)
file(READ "${EXAMPLES}/example.dbc" dbc_contents)
set(bom_database "${CMAKE_CURRENT_BINARY_DIR}/utf8-with-bom.dbc")
file(WRITE "${bom_database}" "${utf8_bom}${dbc_contents}")
execute_process(
  COMMAND "${REPLAY}" "${bom_database}" "${EXAMPLES}/replay.log"
  RESULT_VARIABLE result
  OUTPUT_VARIABLE output
  ERROR_VARIABLE errors
  TIMEOUT 3
)
if(NOT result STREQUAL "0" OR NOT output STREQUAL expected OR NOT errors STREQUAL "")
  message(FATAL_ERROR "UTF-8 BOM replay exit=${result}\nExpected:\n${expected}\nActual:\n${output}\nStderr:\n${errors}")
endif()

execute_process(
  COMMAND "${REPLAY}" "${CMAKE_CURRENT_LIST_DIR}/multiplex.dbc" "${CMAKE_CURRENT_LIST_DIR}/multiplex.log"
  RESULT_VARIABLE result
  OUTPUT_VARIABLE output
  ERROR_VARIABLE errors
  TIMEOUT 3
)
set(expected "1 00000123 Status.Selector=1\n1 00000123 Status.Flags=2748\n2 00000123 Status.Selector=2\n2 00000123 Status.Offset=-16\n")
if(NOT result STREQUAL "0" OR NOT output STREQUAL expected OR NOT errors STREQUAL "")
  message(FATAL_ERROR "Multiplexed replay exit=${result}\nExpected:\n${expected}\nActual:\n${output}\nStderr:\n${errors}")
endif()

file(WRITE "${CMAKE_CURRENT_BINARY_DIR}/short-frame.log" "0 003 FE\n")
execute_process(
  COMMAND "${REPLAY}" "${EXAMPLES}/example.dbc" "${CMAKE_CURRENT_BINARY_DIR}/short-frame.log"
  RESULT_VARIABLE result
  OUTPUT_VARIABLE output
  ERROR_VARIABLE errors
  TIMEOUT 3
)
if(NOT result STREQUAL "1" OR NOT output STREQUAL "" OR NOT errors MATCHES "short-frame[.]log:1: expected 2 payload bytes")
  message(FATAL_ERROR "Short frame exit=${result}\nStdout:\n${output}\nStderr:\n${errors}")
endif()

set(out_of_order_log "${CMAKE_CURRENT_BINARY_DIR}/out-of-order.log")
file(WRITE "${out_of_order_log}" "2 003 FE3F\n1 003 0500\n")
foreach(option IN ITEMS "" --aggregate)
  execute_process(
    COMMAND "${REPLAY}" ${option} "${EXAMPLES}/example.dbc" "${out_of_order_log}"
    RESULT_VARIABLE result
    ERROR_VARIABLE errors
    OUTPUT_QUIET
    TIMEOUT 3
  )
  if(NOT result STREQUAL "1" OR NOT errors MATCHES "out-of-order[.]log:2: timestamps must be nondecreasing")
    message(FATAL_ERROR "Out-of-order three-column replay ${option} exit=${result}\nStderr:\n${errors}")
  endif()
endforeach()

set(stdin_short_log "${CMAKE_CURRENT_BINARY_DIR}/stdin-short-frame.log")
file(WRITE "${stdin_short_log}" "# Recorded frame follows\n0 003 FE")
execute_process(
  COMMAND "${REPLAY}" "${EXAMPLES}/example.dbc" -
  INPUT_FILE "${stdin_short_log}"
  RESULT_VARIABLE result
  OUTPUT_VARIABLE output
  ERROR_VARIABLE errors
  TIMEOUT 3
)
if(NOT result STREQUAL "1" OR NOT output STREQUAL "" OR NOT errors MATCHES "stdin:2: expected 2 payload bytes")
  message(FATAL_ERROR "Short frame from stdin exit=${result}\nStdout:\n${output}\nStderr:\n${errors}")
endif()

set(physical_log "${CMAKE_CURRENT_BINARY_DIR}/physical-values.log")
file(WRITE "${physical_log}" "0 003 FE3F\n5 006 7B00F4FF28000000\n5 007 0080\n")
execute_process(
  COMMAND "${REPLAY}" --physical "${EXAMPLES}/example.dbc" "${physical_log}"
  RESULT_VARIABLE result
  OUTPUT_VARIABLE output
  ERROR_VARIABLE errors
  TIMEOUT 3
)
set(expected "0 003 GPSAltitude.GPSAltitude=-2 M\n5 006 BatteryCurrent.RawBattCurrent=-798 A\n5 006 BatteryCurrent.SmoothBattCurrent=6 A\n5 006 BatteryCurrent.BattVoltage=12.3 V\n5 007 PowerState.PowerState=2\n")
if(NOT result STREQUAL "0" OR NOT output STREQUAL expected OR NOT errors STREQUAL "")
  message(FATAL_ERROR "Physical replay exit=${result}\nExpected:\n${expected}\nActual:\n${output}\nStderr:\n${errors}")
endif()

set(candump_log "${CMAKE_CURRENT_BINARY_DIR}/candump.log")
file(WRITE "${candump_log}"
  "(0.000001) vcan0 003#FE3F R\n(0.000002) vcan1 007#0080\n(0.000001001) vcan0 003#0500\n")
execute_process(
  COMMAND "${REPLAY}" --candump "${EXAMPLES}/example.dbc" "${candump_log}"
  RESULT_VARIABLE result
  OUTPUT_VARIABLE output
  ERROR_VARIABLE errors
  TIMEOUT 3
)
set(expected "0.000001 vcan0 003 GPSAltitude.GPSAltitude=-2\n0.000002 vcan1 007 PowerState.PowerState=2\n0.000001001 vcan0 003 GPSAltitude.GPSAltitude=5\n")
if(NOT result STREQUAL "0" OR NOT output STREQUAL expected OR NOT errors STREQUAL "")
  message(FATAL_ERROR "Candump replay exit=${result}\nExpected:\n${expected}\nActual:\n${output}\nStderr:\n${errors}")
endif()

set(invalid_candump_log "${CMAKE_CURRENT_BINARY_DIR}/invalid-candump.log")
file(WRITE "${invalid_candump_log}" "(0.0000a1) vcan0 003#FE3F\n")
execute_process(
  COMMAND "${REPLAY}" --candump "${EXAMPLES}/example.dbc" "${invalid_candump_log}"
  RESULT_VARIABLE result
  OUTPUT_VARIABLE output
  ERROR_VARIABLE errors
  TIMEOUT 3
)
if(NOT result STREQUAL "1" OR NOT output STREQUAL "" OR NOT errors MATCHES "invalid-candump[.]log:1: expected a candump timestamp")
  message(FATAL_ERROR "Invalid candump timestamp replay exit=${result}\nStdout:\n${output}\nStderr:\n${errors}")
endif()

set(csv_dbc "${CMAKE_CURRENT_BINARY_DIR}/csv-signal.dbc")
set(csv_log "${CMAKE_CURRENT_BINARY_DIR}/csv-signal.log")
file(WRITE "${csv_dbc}" [=[
VERSION "0.1"

NS_ :

BS_:

BU_: Sender Receiver

BO_ 257 Counter: 8 Sender
 SG_ Ticks : 0|64@1+ (1,0) [0|18446744073709551615] "m,s" Receiver
]=])
file(WRITE "${csv_log}" "0 101 FFFFFFFFFFFFFFFF\n")
execute_process(
  COMMAND "${REPLAY}" --csv "${csv_dbc}" "${csv_log}"
  RESULT_VARIABLE result
  OUTPUT_VARIABLE output
  ERROR_VARIABLE errors
  TIMEOUT 3
)
set(csv_header "timestamp,timestamp_unit,interface,can_id,message,signal,value,unit\n")
set(expected "${csv_header}\"0\",\"ms\",\"\",\"101\",\"Counter\",\"Ticks\",18446744073709551615,\"\"\n")
if(NOT result STREQUAL "0" OR NOT output STREQUAL expected OR NOT errors STREQUAL "")
  message(FATAL_ERROR "Raw CSV replay exit=${result}\nExpected:\n${expected}\nActual:\n${output}\nStderr:\n${errors}")
endif()

file(WRITE "${csv_log}" "(1.234567) vcan0 101#0500000000000000\n")
execute_process(
  COMMAND "${REPLAY}" --csv --candump --physical "${csv_dbc}" "${csv_log}"
  RESULT_VARIABLE result
  OUTPUT_VARIABLE output
  ERROR_VARIABLE errors
  TIMEOUT 3
)
set(expected "${csv_header}\"1.234567\",\"s\",\"vcan0\",\"101\",\"Counter\",\"Ticks\",5,\"m,s\"\n")
if(NOT result STREQUAL "0" OR NOT output STREQUAL expected OR NOT errors STREQUAL "")
  message(FATAL_ERROR "Physical CSV replay exit=${result}\nExpected:\n${expected}\nActual:\n${output}\nStderr:\n${errors}")
endif()

execute_process(
  COMMAND "${REPLAY}" --csv --candump --physical "${csv_dbc}" -
  INPUT_FILE "${csv_log}"
  RESULT_VARIABLE result
  OUTPUT_VARIABLE output
  ERROR_VARIABLE errors
  TIMEOUT 3
)
if(NOT result STREQUAL "0" OR NOT output STREQUAL expected OR NOT errors STREQUAL "")
  message(FATAL_ERROR "Physical CSV replay from stdin exit=${result}\nExpected:\n${expected}\nActual:\n${output}\nStderr:\n${errors}")
endif()

set(clock_dbc "${CMAKE_CURRENT_BINARY_DIR}/physical-clock.dbc")
set(clock_log "${CMAKE_CURRENT_BINARY_DIR}/physical-clock.log")
file(WRITE "${clock_dbc}" [=[
BS_:
BU_: Sender Receiver
BO_ 291 Clock: 8 Sender
 SG_ SinceReference : 0|64@1+ (1,-1700000000000000000) [0|1000000] "ns" Receiver
BO_ 292 SignedClock: 8 Sender
 SG_ BeforeReference : 0|64@1- (1,1700000000000000000) [-1000000|0] "ns" Receiver
BO_ 293 ExactClock: 8 Sender
 SG_ Ticks : 0|64@1+ (1.5,-1e-30) [0|1e30] "ns" Receiver
]=])
file(WRITE "${clock_log}" "0 123 01002A36FE9C9717\n1 124 FFFFD5C9016368E8\n2 125 0200000000002000\n")
set(clock_text [=[0 123 Clock.SinceReference=1 ns
1 124 SignedClock.BeforeReference=-1 ns
2 125 ExactClock.Ticks=13510798882111490 ns
]=])
set(clock_csv_rows [=["0","ms","","123","Clock","SinceReference",1,"ns"
"1","ms","","124","SignedClock","BeforeReference",-1,"ns"
"2","ms","","125","ExactClock","Ticks",13510798882111490,"ns"
]=])
foreach(format IN ITEMS text csv)
  if(format STREQUAL "csv")
    set(format_args --csv)
    set(expected "${csv_header}${clock_csv_rows}")
  else()
    set(format_args)
    set(expected "${clock_text}")
  endif()
  execute_process(
    COMMAND "${REPLAY}" --physical ${format_args} "${clock_dbc}" "${clock_log}"
    RESULT_VARIABLE result
    OUTPUT_VARIABLE output
    ERROR_VARIABLE errors
    TIMEOUT 3
  )
  if(NOT result STREQUAL "0" OR NOT output STREQUAL expected OR NOT errors STREQUAL "")
    message(FATAL_ERROR "Physical clock ${format} replay exit=${result}\nExpected:\n${expected}\nActual:\n${output}\nStderr:\n${errors}")
  endif()
endforeach()

if(EXISTS "/dev/full")
  execute_process(
    COMMAND "${REPLAY}" --csv "${EXAMPLES}/example.dbc" "${EXAMPLES}/replay.log"
    OUTPUT_FILE "/dev/full"
    RESULT_VARIABLE result
    ERROR_VARIABLE errors
    TIMEOUT 3
  )
  if(NOT result STREQUAL "1" OR NOT errors MATCHES "could not write replay output")
    message(FATAL_ERROR "Replay with a full output device exited ${result}\nStderr:\n${errors}")
  endif()
endif()
