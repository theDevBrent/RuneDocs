package main

import "core:fmt"
import "core:os"
import "core:path/filepath"
import "core:strings"

build_docs :: proc() -> os.Error {
	ensure_dir("build") or_return

	pages := make([dynamic]Page)
	defer delete(pages)

	collect_markdown_pages("docs", &pages) or_return
	collect_source_pages("src", &pages) or_return
	collect_source_pages("examples", &pages) or_return

	write_assets() or_return
	write_pages(pages) or_return
	write_index(pages) or_return

	return nil
}

collect_markdown_pages :: proc(root: string, pages: ^[dynamic]Page) -> os.Error {
	if !directory_exists(root) {
		return nil
	}

	w := os.walker_create(root)
	defer os.walker_destroy(&w)

	for info in os.walker_walk(&w) {
		if _, err := os.walker_error(&w); err != nil {
			return err
		}
		if info.type == .Directory {
			continue
		}
		if !strings.has_suffix(info.fullpath, ".md") {
			continue
		}

		data := os.read_entire_file(info.fullpath, context.allocator) or_return
		defer delete(data)

		title := title_from_markdown(string(data), filepath.stem(info.fullpath))
		body := markdown_to_html(string(data))
		defer delete(body)

		out_path := output_path_for(root, info.fullpath, ".html")
		defer delete(out_path)

		source_path := project_relative_path(info.fullpath)
		defer delete(source_path)

		append(
			pages,
			Page {
				title = strings.clone(title),
				source_path = strings.clone(source_path),
				output_path = strings.clone(out_path),
				html = strings.clone(body),
			},
		)
	}

	return nil
}

collect_source_pages :: proc(root: string, pages: ^[dynamic]Page) -> os.Error {
	if !directory_exists(root) {
		return nil
	}

	w := os.walker_create(root)
	defer os.walker_destroy(&w)

	for info in os.walker_walk(&w) {
		if _, err := os.walker_error(&w); err != nil {
			return err
		}
		if info.type == .Directory {
			if strings.has_suffix(info.fullpath, "build") {
				os.walker_skip_dir(&w)
			}
			continue
		}
		if !is_source_file(info.fullpath) {
			continue
		}

		data := os.read_entire_file(info.fullpath, context.allocator) or_return
		defer delete(data)

		doc_html := source_comments_to_html(string(data))
		defer delete(doc_html)
		if len(doc_html) == 0 {
			continue
		}

		source_path := project_relative_path(info.fullpath)
		defer delete(source_path)

		title := fmt.tprintf("%s comments", source_path)
		out_path := output_path_for(root, info.fullpath, ".html")
		defer delete(out_path)

		append(
			pages,
			Page {
				title = strings.clone(title),
				source_path = strings.clone(source_path),
				output_path = strings.clone(out_path),
				html = strings.clone(doc_html),
			},
		)
	}

	return nil
}

write_pages :: proc(pages: [dynamic]Page) -> os.Error {
	for page in pages {
		output_file := filepath.join({"build", page.output_path}) or_return
		defer delete(output_file)

		output_dir, _ := filepath.split(output_file)
		if len(output_dir) > 0 {
			ensure_dir(output_dir) or_return
		}

		html := render_page(page.title, page.html, page.source_path, page.output_path, pages[:])
		defer delete(html)

		os.write_entire_file(output_file, html) or_return
	}

	return nil
}

write_index :: proc(pages: [dynamic]Page) -> os.Error {
	body := strings.builder_make()
	defer strings.builder_destroy(&body)

	fmt.sbprintfln(&body, "<section class=\"hero\">")
	fmt.sbprintfln(&body, "<h1>Documentation</h1>")
	fmt.sbprintfln(&body, "<p>Generated from Markdown documents and source comments.</p>")
	fmt.sbprintfln(&body, "</section>")
	fmt.sbprintfln(&body, "<section>")
	fmt.sbprintfln(&body, "<h2>Page Tree</h2>")
	fmt.sbprintfln(&body, "<p>The sidebar groups generated pages by their source directory.</p>")
	fmt.sbprintfln(&body, "</section>")

	index_page := Page {
		title       = "Documentation",
		source_path = "docs/ and src/",
		output_path = "index.html",
		html        = strings.to_string(body),
	}

	html := render_page(
		index_page.title,
		index_page.html,
		index_page.source_path,
		index_page.output_path,
		pages[:],
	)
	defer delete(html)

	os.write_entire_file("build/index.html", html) or_return
	return nil
}

write_assets :: proc() -> os.Error {
	css := `* {
	box-sizing: border-box;
}

:root {
	color-scheme: light;
	--bg: #f7f7f4;
	--panel: #ffffff;
	--text: #202124;
	--muted: #6b6f76;
	--border: #d9d7cf;
	--accent: #0f766e;
}

body {
	margin: 0;
	font-family: -apple-system, BlinkMacSystemFont, "Segoe UI", sans-serif;
	background: var(--bg);
	color: var(--text);
	line-height: 1.55;
}

.site-header {
	border-bottom: 1px solid var(--border);
	background: var(--panel);
}

.site-header a {
	display: inline-block;
	padding: 16px 24px;
	color: var(--text);
	font-weight: 700;
	text-decoration: none;
}

.layout {
	display: grid;
	grid-template-columns: 280px minmax(0, 1fr);
	min-height: calc(100vh - 57px);
}

.sidebar {
	border-right: 1px solid var(--border);
	background: var(--panel);
	padding: 20px 16px;
	overflow-y: auto;
}

.nav-title {
	display: block;
	color: var(--muted);
	font-size: 12px;
	font-weight: 700;
	letter-spacing: 0;
	text-transform: uppercase;
	margin: 0 0 16px;
}

.nav-group {
	margin: 0 0 22px;
}

.nav-group h2 {
	color: var(--text);
	font-size: 13px;
	line-height: 1.25;
	margin: 0 0 8px;
}

.nav-group ul {
	list-style: none;
	padding: 0;
	margin: 0;
}

.nav-group li {
	margin: 2px 0;
}

.nav-group a {
	display: block;
	border-radius: 6px;
	color: var(--text);
	font-size: 14px;
	line-height: 1.3;
	padding: 7px 8px;
	text-decoration: none;
}

.nav-group a:hover {
	background: #eef2ef;
}

.nav-group a.active {
	background: #dcebe7;
	color: #0b4f4a;
	font-weight: 700;
}

main {
	width: min(920px, calc(100vw - 32px));
	margin: 32px auto 64px;
}

.source {
	color: var(--muted);
	font-size: 14px;
	margin-bottom: 24px;
}

h1, h2, h3 {
	line-height: 1.2;
	margin: 28px 0 12px;
}

p {
	margin: 0 0 16px;
}

pre {
	overflow-x: auto;
	padding: 16px;
	background: #202124;
	color: #f7f7f4;
	border-radius: 6px;
}

code {
	font-family: "SFMono-Regular", Consolas, monospace;
}

a {
	color: var(--accent);
}

@media (max-width: 760px) {
	.layout {
		display: block;
	}

	.sidebar {
		border-right: 0;
		border-bottom: 1px solid var(--border);
		max-height: 45vh;
	}
}
`
	os.write_entire_file("build/style.css", css) or_return
	return nil
}

render_page :: proc(title, body, source_path, output_path: string, pages: []Page) -> string {
	out := strings.builder_make()
	defer strings.builder_destroy(&out)

	css_href := relative_asset_path(output_path, "style.css")
	defer delete(css_href)
	index_href := relative_asset_path(output_path, "index.html")
	defer delete(index_href)
	nav := render_sidebar(pages, output_path)
	defer delete(nav)

	fmt.sbprintfln(&out, "<!doctype html>")
	fmt.sbprintfln(&out, "<html lang=\"en\">")
	fmt.sbprintfln(&out, "<head>")
	fmt.sbprintfln(&out, "<meta charset=\"utf-8\">")
	fmt.sbprintfln(
		&out,
		"<meta name=\"viewport\" content=\"width=device-width, initial-scale=1\">",
	)
	fmt.sbprintfln(&out, "<title>%s</title>", html_escape(title))
	fmt.sbprintfln(&out, "<link rel=\"stylesheet\" href=\"%s\">", html_escape(css_href))
	fmt.sbprintfln(&out, "</head>")
	fmt.sbprintfln(&out, "<body>")
	fmt.sbprintfln(
		&out,
		"<header class=\"site-header\"><a href=\"%s\">docin</a></header>",
		html_escape(index_href),
	)
	fmt.sbprintfln(&out, "<div class=\"layout\">")
	fmt.sbprintfln(&out, "%s", nav)
	fmt.sbprintfln(&out, "<main>")
	fmt.sbprintfln(&out, "<div class=\"source\">Source: %s</div>", html_escape(source_path))
	fmt.sbprintfln(&out, "%s", body)
	fmt.sbprintfln(&out, "</main>")
	fmt.sbprintfln(&out, "</div>")
	fmt.sbprintfln(&out, "</body>")
	fmt.sbprintfln(&out, "</html>")

	return strings.clone(strings.to_string(out))
}

render_sidebar :: proc(pages: []Page, current_output_path: string) -> string {
	out := strings.builder_make()
	defer strings.builder_destroy(&out)

	fmt.sbprintfln(&out, "<aside class=\"sidebar\">")
	fmt.sbprintfln(&out, "<span class=\"nav-title\">Pages</span>")
	for page, i in pages {
		dir := page_directory(page.output_path)
		first_in_dir := true
		for previous in pages[:i] {
			if page_directory(previous.output_path) == dir {
				first_in_dir = false
				break
			}
		}
		if !first_in_dir {
			continue
		}

		fmt.sbprintfln(&out, "<section class=\"nav-group\">")
		fmt.sbprintfln(&out, "<h2>%s</h2>", html_escape(dir))
		fmt.sbprintfln(&out, "<ul>")
		for nav_page in pages {
			if page_directory(nav_page.output_path) != dir {
				continue
			}

			href := relative_asset_path(current_output_path, nav_page.output_path)
			defer delete(href)

			active_class := ""
			if nav_page.output_path == current_output_path {
				active_class = " class=\"active\""
			}

			fmt.sbprintfln(
				&out,
				"<li><a%s href=\"%s\">%s</a></li>",
				active_class,
				html_escape(href),
				html_escape(nav_page.title),
			)
		}
		fmt.sbprintfln(&out, "</ul>")
		fmt.sbprintfln(&out, "</section>")
	}
	fmt.sbprintfln(&out, "</aside>")

	return strings.clone(strings.to_string(out))
}

page_directory :: proc(output_path: string) -> string {
	dir, _ := filepath.split(output_path)
	dir = strings.trim_right(dir, "/\\")
	if len(dir) == 0 {
		return "root"
	}
	return dir
}

html_escape :: proc(input: string) -> string {
	out := strings.builder_make()
	defer strings.builder_destroy(&out)

	for ch in input {
		switch ch {
		case '&':
			fmt.sbprintf(&out, "&amp;")
		case '<':
			fmt.sbprintf(&out, "&lt;")
		case '>':
			fmt.sbprintf(&out, "&gt;")
		case '"':
			fmt.sbprintf(&out, "&quot;")
		case '\'':
			fmt.sbprintf(&out, "&#39;")
		case:
			fmt.sbprintf(&out, "%c", ch)
		}
	}

	return strings.clone(strings.to_string(out))
}

flush_paragraph :: proc(out, paragraph: ^strings.Builder) {
	if strings.builder_len(paragraph^) == 0 {
		return
	}

	fmt.sbprintfln(out, "<p>%s</p>", strings.to_string(paragraph^))
	strings.builder_reset(paragraph)
}

flush_comment_block :: proc(out, block: ^strings.Builder) {
	if strings.builder_len(block^) == 0 {
		return
	}

	html := markdown_to_html(strings.to_string(block^))
	defer delete(html)
	fmt.sbprintfln(out, "<section class=\"comment-block\">%s</section>", html)
	strings.builder_reset(block)
}

title_from_markdown :: proc(markdown, fallback: string) -> string {
	text := markdown
	for line in strings.split_lines_iterator(&text) {
		trimmed := strings.trim_space(line)
		if strings.has_prefix(trimmed, "# ") {
			return strings.clone(strings.trim_space(trimmed[2:]))
		}
	}
	return strings.clone(fallback)
}

output_path_for :: proc(root, fullpath, extension: string) -> string {
	rel := project_relative_path(fullpath)
	defer delete(rel)
	stem := strings.trim_suffix(rel, filepath.ext(rel))
	return strings.clone(fmt.tprintf("%s%s", stem, extension))
}

project_relative_path :: proc(path: string) -> string {
	cwd, err := os.get_working_directory(context.temp_allocator)
	if err != nil {
		return strings.clone(path)
	}
	prefix := fmt.tprintf("%s/", cwd)
	rel := strings.trim_prefix(path, prefix)
	return strings.clone(rel)
}

relative_asset_path :: proc(output_path, asset: string) -> string {
	out := strings.builder_make()
	defer strings.builder_destroy(&out)

	for ch in output_path {
		if ch == '/' || ch == '\\' {
			fmt.sbprintf(&out, "../")
		}
	}
	fmt.sbprintf(&out, "%s", asset)
	return strings.clone(strings.to_string(out))
}

is_source_file :: proc(path: string) -> bool {
	ext := filepath.ext(path)
	switch ext {
	case ".odin", ".c", ".h", ".cpp", ".hpp", ".rs", ".go", ".js", ".ts", ".py":
		return true
	}
	return false
}

directory_exists :: proc(path: string) -> bool {
	info, err := os.stat(path, context.temp_allocator)
	return err == nil && info.type == .Directory
}

ensure_dir :: proc(path: string) -> os.Error {
	err := os.mkdir_all(path)
	if err == .Exist {
		return nil
	}
	return err
}

markdown_to_html :: proc(markdown: string) -> string {
	out := strings.builder_make()
	defer strings.builder_destroy(&out)

	in_code := false
	paragraph := strings.builder_make()
	defer strings.builder_destroy(&paragraph)

	text := markdown
	for line in strings.split_lines_iterator(&text) {
		trimmed := strings.trim_space(line)

		if strings.has_prefix(trimmed, "```") {
			flush_paragraph(&out, &paragraph)
			if in_code {
				fmt.sbprintfln(&out, "</code></pre>")
				in_code = false
			} else {
				fmt.sbprintfln(&out, "<pre><code>")
				in_code = true
			}
			continue
		}

		if in_code {
			fmt.sbprintfln(&out, "%s", html_escape(line))
			continue
		}

		if len(trimmed) == 0 {
			flush_paragraph(&out, &paragraph)
			continue
		}

		if strings.has_prefix(trimmed, "### ") {
			flush_paragraph(&out, &paragraph)
			fmt.sbprintfln(&out, "<h3>%s</h3>", html_escape(trimmed[4:]))
		} else if strings.has_prefix(trimmed, "## ") {
			flush_paragraph(&out, &paragraph)
			fmt.sbprintfln(&out, "<h2>%s</h2>", html_escape(trimmed[3:]))
		} else if strings.has_prefix(trimmed, "# ") {
			flush_paragraph(&out, &paragraph)
			fmt.sbprintfln(&out, "<h1>%s</h1>", html_escape(trimmed[2:]))
		} else {
			if strings.builder_len(paragraph) > 0 {
				fmt.sbprintf(&paragraph, " ")
			}
			fmt.sbprintf(&paragraph, "%s", html_escape(trimmed))
		}
	}

	flush_paragraph(&out, &paragraph)
	if in_code {
		fmt.sbprintfln(&out, "</code></pre>")
	}

	return strings.clone(strings.to_string(out))
}

source_comments_to_html :: proc(source: string) -> string {
	out := strings.builder_make()
	defer strings.builder_destroy(&out)

	block := strings.builder_make()
	defer strings.builder_destroy(&block)

	text := source
	for line in strings.split_lines_iterator(&text) {
		trimmed := strings.trim_left_space(line)

		comment: string
		if strings.has_prefix(trimmed, "///") {
			comment = strings.trim_space(trimmed[3:])
		} else if strings.has_prefix(trimmed, "//!") {
			comment = strings.trim_space(trimmed[3:])
		} else if strings.has_prefix(trimmed, "//") {
			comment = strings.trim_space(trimmed[2:])
		} else {
			flush_comment_block(&out, &block)
			continue
		}

		if len(comment) == 0 {
			fmt.sbprintfln(&block, "")
		} else {
			fmt.sbprintfln(&block, "%s", comment)
		}
	}

	flush_comment_block(&out, &block)
	return strings.clone(strings.to_string(out))
}
