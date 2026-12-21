# Vesper academic modules

The embedded resources are built offline against Calix Aurora desktop. Copy this directory to desktop/ios-lab in the matching Aurora checkout (alongside src and node_modules). With Aurora dependencies installed run `node build.mjs <path-to-CalixiOS>`. Use Aurora's learning_calendar.enrollment.SOURCES for Academics/Sources.json. Check the phone layouts and run the smoke tests on macOS before shipping. Only the matching local WebKit page may invoke each module's native storage commands.
