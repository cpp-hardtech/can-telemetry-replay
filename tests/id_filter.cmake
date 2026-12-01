function(expect_replay scenario expected_result expected_output error_pattern)
  execute_process(
    COMMAND "${REPLAY}" ${ARGN}
    RESULT_VARIABLE result
    OUTPUT_VARIABLE output
    ERROR_VARIABLE errors
    TIMEOUT 3
  )
  if(NOT result STREQUAL expected_result OR NOT output STREQUAL expected_output OR
      NOT errors MATCHES "${error_pattern}")
    message(FATAL_ERROR "${scenario} exit=${result}, expected ${expected_result}\nExpected stdout:\n${expected_output}\nActual stdout:\n${output}\nExpected stderr pattern: ${error_pattern}\nStderr:\n${errors}")
  endif()
endfunction()

set(dbc "${CMAKE_CURRENT_BINARY_DIR}/id-filter.dbc")
file(WRITE "${dbc}" [=[
VERSION "0.1"

NS_ :

BS_:

BU_: Sender Receiver

BO_ 291 StandardReading: 1 Sender
 SG_ Value : 0|8@1+ (2,0) [0|510] "V" Receiver
BO_ 2147483939 ExtendedReading: 1 Sender
 SG_ Value : 0|8@1+ (0.5,1) [1|128.5] "V" Receiver
BO_ 292 OtherReading: 2 Sender
 SG_ Value : 0|8@1+ (1,0) [0|255] "V" Receiver
]=])

set(log "${CMAKE_CURRENT_BINARY_DIR}/id-filter.log")
file(WRITE "${log}" "0 123 05\n1 124 0100\n2 00000123 07\n3 123 09\n")
set(first_standard "0 123 StandardReading.Value=5\n")
set(last_standard "3 123 StandardReading.Value=9\n")
set(extended "2 00000123 ExtendedReading.Value=7\n")

expect_replay("Count frames including identifiers missing from the DBC" 0
  "003 2 GPSAltitude\n007 1 PowerState\n101 1 -\n" "^$"
  --frame-counts "${EXAMPLES}/example.dbc" "${EXAMPLES}/replay.log")
expect_replay("Select only an unknown identifier when counting frames" 0 "101 1 -\n" "^$"
  --frame-counts --id 101 "${EXAMPLES}/example.dbc" "${EXAMPLES}/replay.log")
expect_replay("Count standard and extended identifiers separately" 0
  "123 2 StandardReading\n00000123 1 ExtendedReading\n" "^$"
  --frame-counts --id 123 --id 00000123 "${dbc}" "${log}")
set(count_csv_header "interface,can_id,count,message\n")
expect_replay("Frame counts CSV includes known and unknown identifiers" 0
  "${count_csv_header}\"\",\"003\",2,\"GPSAltitude\"\n\"\",\"007\",1,\"PowerState\"\n\"\",\"101\",1,\"\"\n"
  "^$" --frame-counts --csv "${EXAMPLES}/example.dbc" "${EXAMPLES}/replay.log")

expect_replay("Standard ID" 0 "${first_standard}${last_standard}" "^$"
  --id 123 "${dbc}" "${log}")
expect_replay("Extended ID with same numeric value" 0 "${extended}" "^$"
  --id 00000123 "${dbc}" "${log}")
expect_replay("Repeated IDs in recorded order" 0 "${first_standard}${extended}${last_standard}" "^$"
  --id 00000123 --id 123 --id 123 "${dbc}" "${log}")

set(candump_log "${CMAKE_CURRENT_BINARY_DIR}/id-filter-candump.log")
file(WRITE "${candump_log}"
  "(2.000000) can0 123#05\n(2.000001) can1 00000123#07\n(2.000001) can1 123#09\n(2.000002) can2 123#0B\n")
set(csv_header "timestamp,timestamp_unit,interface,can_id,message,signal,value,unit\n")
expect_replay("Candump ID filter with physical CSV output" 0
  "${csv_header}\"2.000001\",\"s\",\"can1\",\"00000123\",\"ExtendedReading\",\"Value\",4.5,\"V\"\n" "^$"
  --candump --id 00000123 --physical --csv "${dbc}" "${candump_log}")
expect_replay("One candump interface" 0
  "2.000001 can1 00000123 ExtendedReading.Value=7\n2.000001 can1 123 StandardReading.Value=9\n" "^$"
  --interface can1 --candump "${dbc}" "${candump_log}")
expect_replay("Repeated interfaces intersect CAN ID selection in recorded order" 0
  "2.000000 can0 123 StandardReading.Value=5\n2.000001 can1 123 StandardReading.Value=9\n" "^$"
  --candump --interface can1 --interface can0 --interface can1 --id 123 "${dbc}" "${candump_log}")
expect_replay("Candump interface and ID filters with physical CSV output" 0
  "${csv_header}\"2.000001\",\"s\",\"can1\",\"123\",\"StandardReading\",\"Value\",18,\"V\"\n" "^$"
  --candump --interface can1 --id 123 --physical --csv "${dbc}" "${candump_log}")
expect_replay("CSV without matching interfaces" 0 "${csv_header}" "^$"
  --candump --interface can9 --csv "${dbc}" "${candump_log}")

expect_replay("Count frames separately for each recorded interface" 0
  "can0 123 1 StandardReading\ncan1 123 1 StandardReading\ncan1 00000123 1 ExtendedReading\ncan2 123 1 StandardReading\n"
  "^$" --frame-counts --candump "${dbc}" "${candump_log}")
expect_replay("Combine frame count interface and ID filters" 0 "can1 123 1 StandardReading\n" "^$"
  --frame-counts --candump --interface can1 --id 123 "${dbc}" "${candump_log}")
expect_replay("No matching frame counts" 0 "" "^$"
  --frame-counts --candump --interface can9 "${dbc}" "${candump_log}")
string(CONCAT count_csv_rows "${count_csv_header}"
  "\"can0\",\"123\",1,\"StandardReading\"\n"
  "\"can1\",\"123\",1,\"StandardReading\"\n"
  "\"can1\",\"00000123\",1,\"ExtendedReading\"\n"
  "\"can2\",\"123\",1,\"StandardReading\"\n")
expect_replay("Count CSV separates recorded interfaces and identifier widths" 0 "${count_csv_rows}"
  "^$" --frame-counts --csv --candump "${dbc}" "${candump_log}")
expect_replay("Frame counts CSV with no matching interfaces" 0 "${count_csv_header}" "^$"
  --frame-counts --csv --candump --interface can9 "${dbc}" "${candump_log}")
execute_process(COMMAND "${REPLAY}" --frame-counts --candump --interface can1 --id 123 "${dbc}" -
  INPUT_FILE "${candump_log}"
  RESULT_VARIABLE result OUTPUT_VARIABLE output ERROR_VARIABLE errors TIMEOUT 3
)
if(NOT result STREQUAL "0" OR NOT output STREQUAL "can1 123 1 StandardReading\n"
   OR NOT errors STREQUAL "")
  message(FATAL_ERROR "Unexpected frame counts from stdin (exit ${result})\n${output}${errors}")
endif()

set(candump_short_log "${CMAKE_CURRENT_BINARY_DIR}/interface-filter-short-frame.log")
file(WRITE "${candump_short_log}" "(2.000000) can2 124#01\n")
expect_replay("Invalid payload length on an unselected interface" 1 ""
  "interface-filter-short-frame[.]log:1: expected 2 payload bytes"
  --candump --interface can1 "${dbc}" "${candump_short_log}")
set(count_short_log "${CMAKE_CURRENT_BINARY_DIR}/count-short-frame.log")
file(WRITE "${count_short_log}" "(2.000000) can1 123#05\n(2.000001) can2 124#01\n")
expect_replay("Frame counts validate an unselected frame before writing the report" 1 ""
  "count-short-frame[.]log:2: expected 2 payload bytes"
  --frame-counts --candump --interface can1 "${dbc}" "${count_short_log}")
expect_replay("Frame counts CSV validates the entire input before writing the header" 1 ""
  "count-short-frame[.]log:2: expected 2 payload bytes"
  --frame-counts --csv --candump --interface can1 "${dbc}" "${count_short_log}")
expect_replay("Interface requires candump input" 2 "" "--interface requires --candump"
  --interface can1 "${dbc}" "${log}")
expect_replay("Interface name must be one token" 2 "" "invalid interface name for --interface"
  --candump --interface "can 1" "${dbc}" "${candump_log}")
expect_replay("Missing interface operand" 2 "" "." --candump --interface)

expect_replay("CSV without matching frames" 0 "${csv_header}" "^$"
  --csv --id 125 "${dbc}" "${log}")

expect_replay("Aggregate ID filter keeps group inputs and drains at EOF" 0
  "500 004 SOC.SOCavg=20\n1000 004 SOC.SOCavg=30\n2500 004 SOC.SOCavg=50\n" "^$"
  --aggregate --id 004 "${EXAMPLES}/example.dbc" "${EXAMPLES}/energy-replay.log")

set(short_log "${CMAKE_CURRENT_BINARY_DIR}/id-filter-short-frame.log")
file(WRITE "${short_log}" "# OtherReading has a two-byte payload\n0 124 01\n")
expect_replay("Short frame with an unselected ID" 1 ""
  "id-filter-short-frame[.]log:2: expected 2 payload bytes"
  --id 123 "${dbc}" "${short_log}")

foreach(invalid_id IN ITEMS 23 800 20000000 GGG)
  expect_replay("Invalid ID ${invalid_id}" 2 "" "." --id "${invalid_id}" "${dbc}" "${log}")
endforeach()
expect_replay("Missing ID operand" 2 "" "." --id)
foreach(other_mode IN ITEMS --physical --aggregate)
  expect_replay("Frame counts with ${other_mode}" 2 "" "--frame-counts cannot be combined"
    --frame-counts "${other_mode}" "${dbc}" "${log}")
endforeach()
