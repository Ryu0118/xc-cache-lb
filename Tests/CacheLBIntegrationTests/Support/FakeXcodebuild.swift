import Foundation

/// A stand-in for xcodebuild that behaves like Xcode where it matters here: it keeps a record in DerivedData of every
/// source file it compiled, by absolute path and content, and compiles only what that record does not match. A build
/// at another path, or in a DerivedData without the record, compiles everything.
enum FakeXcodebuild {
    static func install(in directory: String, concurrency: String, seconds: Double) throws {
        try FileManager.default.createDirectory(atPath: directory, withIntermediateDirectories: true)
        let path = directory + "/xcodebuild"
        try script(concurrency: concurrency, seconds: seconds).write(toFile: path, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: path)
    }

    private static func script(concurrency: String, seconds: Double) -> String {
        """
        #!/bin/sh
        if [ "$1" = "-version" ]; then echo "Xcode 99.0"; echo "Build version 99A1"; exit 0; fi
        dd=""; prev=""
        for a in "$@"; do [ "$prev" = "-derivedDataPath" ] && dd="$a"; prev="$a"; done
        touch "\(concurrency)/active.$$"
        ls "\(concurrency)" | grep -c '^active' >> "\(concurrency)/samples"
        ls "$dd/../../trash" 2>/dev/null | wc -l | tr -d ' ' >> "\(concurrency)/trash"
        mkdir -p "$dd"; rec="$dd/record.txt"; touch "$rec"; new="$dd/record.new"; : > "$new"
        echo "note: Target dependency graph (1 targets)"
        echo "    Target 'Lib' in project 'App' (no dependencies)"
        fail=0
        for f in $(find . -name '*.swift' | sort); do
          sum=$(cksum < "$f" | cut -d' ' -f1); key="$PWD/${f#./}"
          old=$(grep -F "$key	" "$rec" | cut -f2)
          [ "$old" != "$sum" ] && echo "SwiftCompile normal arm64 $key (in target 'Lib' from project 'App')"
          printf '%s\\t%s\\n' "$key" "$sum" >> "$new"
          grep -q FAIL "$f" && fail=1
        done
        sleep \(seconds)
        rm -f "\(concurrency)/active.$$"
        if [ $fail = 1 ]; then echo "error: FAIL marker"; exit 65; fi
        mv "$new" "$rec"; mkdir -p "$dd/Build/Products"; echo built > "$dd/Build/Products/out"
        # Built, then failed the way Xcode reports it: a test failed, or only code signing failed.
        if grep -rqs TESTS_BROKEN --include='*.swift' .; then printf 'Testing failed:\n\tA test failed\n\n** TEST FAILED **\n'; exit 65; fi
        if grep -rqs CODESIGN_BROKEN --include='*.swift' .; then
          printf '** TEST FAILED **\n\n\nThe following build commands failed:\n\tCodeSign %s/Build/Products/Lib.xctest (in target '"'"'Lib'"'"' from project '"'"'App'"'"')\n\tTesting workspace App with scheme Lib\n(2 failures)\n' "$dd"
          exit 65
        fi
        echo "** BUILD SUCCEEDED **"
        """
    }
}
