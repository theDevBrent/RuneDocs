package main

import "core:fmt"
import "core:os"
import "core:strconv"

main :: proc() {
	args := os.args

	if len(args) > 1 {
		switch args[1] {
		case "build":
			if err := build_docs(); err != nil {
				fmt.eprintfln("RuneDocs: %s", err)
				os.exit(1)
			}
			fmt.println("RuneDocs: generated static docs in build/")
		case "serve":
			port := 8080
			if len(args) > 2 {
				parsed_port, ok := strconv.parse_int(args[2])
				if !ok || parsed_port <= 0 || parsed_port > 65535 {
					fmt.eprintfln("RuneDocs: invalid port %q", args[2])
					os.exit(1)
				}
				port = int(parsed_port)
			}
			serve_docs(port)
		case "help", "-h", "--help":
			print_usage()
			return
		case:
			fmt.eprintfln("RuneDocs: unknown command %q", args[1])
			print_usage()
			os.exit(1)
		}
	} else {
		if err := build_docs(); err != nil {
			fmt.eprintfln("RuneDocs: %s", err)
			os.exit(1)
		}
		fmt.println("RuneDocs: generated static docs in build/")
	}
}

print_usage :: proc() {
	fmt.println("Usage:")
	fmt.println("    RuneDocs build")
	fmt.println("    RuneDocs serve [PORT]")
}
