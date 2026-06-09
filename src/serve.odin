package main

import "core:fmt"
import "core:net"
import "core:os"
import "core:path/filepath"
import "core:strings"


serve_docs :: proc(port: int) {
	if err := build_docs(); err != nil {
		fmt.eprintfln("RuneDocs: %s", err)
		os.exit(1)
	}

	server, listen_err := net.listen_tcp({address = net.IP4_Address{127, 0, 0, 0}, port = port})
	if listen_err != nil {
		fmt.eprintfln("RuneDocs: listen failed: %v", listen_err)
		os.exit(1)
	}
	defer net.close(server)

	fmt.printfln("RuneDocs: serving build/ at http://127.0.0.1:%d", port)
	fmt.println("RuneDocs: press Ctrl-C to stop")

	for {
		client, _, accept_err := net.accept_tcp(server)
		if accept_err != nil {
			fmt.eprintfln("RuneDocs: accept failed: %v", accept_err)
			continue
		}

		handle_client(client)
		net.close(client)
	}
}

handle_client :: proc(client: net.TCP_Socket) {
	buffer: [8192]byte
	n, recv_err := net.recv_tcp(client, buffer[:])
	if recv_err != nil || n <= 0 {
		return
	}

	method, request_path, ok := parse_request_line(string(buffer[:n]))
	if !ok {
		send_text_response(client, 400, "Bad Request", "text/plain", "Bad Request\n")
		return
	}

	if method != "GET" && method != "HEAD" {
		send_text_response(client, 405, "Method Not Allowed", "text/plain", "Method Not Allowed\n")
		return
	}

	file_path := request_to_file_path(request_path)
	defer delete(file_path)
	if len(file_path) == 0 {
		send_text_response(client, 403, "Forbidden", "text/plain", "Forbidden\n")
		return
	}

	data, read_err := os.read_entire_file(file_path, context.allocator)
	if read_err != nil {
		send_text_response(client, 404, "Not Found", "text/plain", "Not Found\n")
		return
	}
	defer delete(data)

	send_file_response(client, 200, "OK", mime_type(file_path), data, method == "HEAD")
}

parse_request_line :: proc(request: string) -> (method, path: string, ok: bool) {
	line_end := strings.index(request, "\n")
	if line_end < 0 {
		return
	}

	line := strings.trim_right(request[:line_end], "\r")
	first_space := strings.index(line, " ")
	if first_space <= 0 {
		return
	}

	rest := strings.trim_left_space(line[first_space + 1:])
	second_space := strings.index(rest, " ")
	if second_space <= 0 {
		return
	}

	return line[:first_space], rest[:second_space], true
}

request_to_file_path :: proc(request_path: string) -> string {
	path := request_path
	if query_index := strings.index(path, "?"); query_index >= 0 {
		path = path[:query_index]
	}

	if path == "/" {
		path = "/index.html"
	}

	path = strings.trim_left(path, "/")
	if strings.contains(path, "..") || strings.contains(path, "\\") {
		return strings.clone("")
	}

	file_path, join_err := filepath.join({"build", path})
	if join_err != nil {
		return strings.clone("")
	}

	return file_path
}

send_file_response :: proc(
	client: net.TCP_Socket,
	status_code: int,
	status_text, content_type: string,
	data: []byte,
	head_only: bool,
) {
	header := fmt.tprintf(
		"HTTP/1.1 %d %s\r\nContent-Type: %s\r\nContent-Length: %d\r\nConnection: close\r\n\r\n",
		status_code,
		status_text,
		content_type,
		len(data),
	)

	send_all(client, transmute([]byte)header)

	if !head_only {
		send_all(client, data)
	}
}

send_text_response :: proc(
	client: net.TCP_Socket,
	status_code: int,
	status_text, content_type, body: string,
) {
	send_file_response(
		client,
		status_code,
		status_text,
		content_type,
		transmute([]byte)body,
		false,
	)
}

send_all :: proc(client: net.TCP_Socket, data: []byte) {
	remaining := data
	for len(remaining) > 0 {
		written, send_err := net.send_tcp(client, remaining)
		if send_err != nil || written <= 0 {
			return
		}

		remaining = remaining[written:]
	}
}

mime_type :: proc(path: string) -> string {
	switch filepath.ext(path) {
	case ".html":
		return "text/html; charset=utf-8"
	case ".css":
		return "text/css; charset=utf-8"
	case ".js":
		return "text/javascript; charset=utf-8"
	case ".json":
		return "application/json; charset=utf-8"
	case ".svg":
		return "image/svg+xml"
	case ".png":
		return "image/png"
	case ".jpg", ".jpeg":
		return "image/jpeg"
	case ".gif":
		return "image/gif"
	case ".ico":
		return "image/x-icon"
	}
	return "application/octet-stream"
}
