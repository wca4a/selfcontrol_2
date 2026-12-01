#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p build/tests
/usr/bin/clang -fobjc-arc -fblocks -framework Foundation \
  -Wno-incomplete-implementation -Wno-nullability-completeness -Wno-incompatible-pointer-types \
  -ICommon -IDaemon -ICommon/Utility -include tests/ScheduleTestSupport.h \
  Common/SCWeeklySchedule.m Daemon/SCScheduleManager.m tests/schedule-tests.m \
  -o build/tests/schedule-tests
build/tests/schedule-tests
