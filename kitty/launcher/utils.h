/*
 * utils.h
 * Copyright (C) 2025 Kovid Goyal <kovid at kovidgoyal.net>
 *
 * Distributed under terms of the GPL3 license.
 */

#pragma once
#include <stddef.h>
#include <stdlib.h>
#include <stdbool.h>
#include <pwd.h>
#include <unistd.h>
#include <stdio.h>
#include <string.h>
#include <limits.h>
#include <errno.h>
#include <sys/stat.h>
#include <fcntl.h>
#include <dirent.h>
#include <limits.h>


static const char *home = NULL;

static void
ensure_home_path(void) {
    if (home) return;
    home = getenv("HOME");
    if (!home || !home[0]) {
        struct passwd *pw = getpwuid(geteuid());
        if (pw) home = pw->pw_dir;
    }
    if (!home || !home[0]) {
        fprintf(stderr, "Fatal error: Cannot determine home directory\n");
        exit(1);
    }
}

#define safe_snprintf(buf, sz, fmt, ...)                                                                        \
    {                                                                                                           \
        int n = snprintf(buf, sz, fmt, __VA_ARGS__);                                                            \
        if (n < 0 || (size_t)n >= sz) {                                                                         \
            fprintf(stderr, "Out of buffer space calling sprintf for format: %s at line: %d\n", fmt, __LINE__); \
            exit(1);                                                                                            \
        }                                                                                                       \
    }

static const char *
home_path_for(const char *username) {
    struct passwd *pw = getpwnam(username);
    if (pw) return pw->pw_dir;
    return NULL;
}

static void
expand_tilde(const char *path, char *ans, size_t ans_sz) {
    if (path[0] != '~') {
        safe_snprintf(ans, ans_sz, "%s", path);
        return;
    }
    const char *prefix = NULL, *sep = "";
    if (path[1] == '/' || path[1] == '\0') {
        // If the path is "~" or "~/something", get the current user's home directory
        ensure_home_path();
        prefix = home;
    } else {
        // If the path is "~user/something", get the specified user's home directory
        char *slash = (char *)strchr(path, '/'); // path is temporarily modified here and then restored
        if (slash) {
            *slash = 0;
            prefix = home_path_for(path + 1);
            *slash = '/';
        } else prefix = home_path_for(path + 1);
        if (prefix) path = slash ? slash - 1 : "a";
        else {
            prefix = "";
            path--;
        }
    }
    // Construct the expanded path
    safe_snprintf(ans, ans_sz, "%s%s%s", prefix, sep, path + 1);
}

static size_t
clean_path(char *path) {
    char *write_ptr = path;
    char *read_ptr = path;
    while (*read_ptr) {
        if (read_ptr[0] != '/') {
            *write_ptr++ = *read_ptr++;
            continue;
        }
        // we have /
        if (read_ptr[1] == '/') {
            read_ptr++;
            continue;
        } // skip one slash of double slash
        if (read_ptr[1] != '.') {
            *write_ptr++ = *read_ptr++;
            continue;
        }
        // we have /.
        if (read_ptr[2] == '/' || !read_ptr[2]) {
            read_ptr += 2;
            continue;
        } // skip /./
        if (read_ptr[2] != '.') {
            *write_ptr++ = *read_ptr++;
            continue;
        }
        // we have /..
        if (read_ptr[3] == '/' || !read_ptr[3]) {
            read_ptr += 3;
            while (write_ptr > path) {
                write_ptr--;
                if (*write_ptr == '/') break;
            }
        } else *write_ptr++ = *read_ptr++;
    }
    // remove trailing slashes
    while (write_ptr > path + 1 && *(write_ptr - 1) == '/') write_ptr--;
    // Null-terminate the normalized path
    *write_ptr++ = '\0';
    return write_ptr - path - 1;
}

static size_t
lexical_absolute_path(const char *relative, char *output, size_t outsz) {
    size_t rlen = strlen(relative);
    char *limit = output + outsz;
    char *write_ptr = output; // Points to the location to write normalized characters
#define _ensure_space(n)                                                                                      \
    if (write_ptr + n + 1 >= limit) {                                                                         \
        fprintf(stderr, "Out of buffer space making absolute path for: %s with cwd: %s\n", relative, output); \
        exit(1);                                                                                              \
    }
    if (relative[0] != '/') {
        if (!getcwd(output, outsz)) {
            perror("Getting the current working directory failed with error");
            exit(1);
        }
        size_t cwdlen = strlen(output);
        write_ptr = output + cwdlen;
        _ensure_space(cwdlen + rlen + 2);
        if (rlen && cwdlen && *(write_ptr - 1) != '/') *(write_ptr++) = '/';
    } else {
        _ensure_space(rlen + 2);
    }
#undef _ensure_space
    // Append the relative path
    memcpy(write_ptr, relative, rlen);
    *(write_ptr + rlen) = 0;
    size_t ans = clean_path(output);
    // Ensure the path is not empty
    if (output[0] == '\0') {
        output[0] = '/';
        output[1] = 0;
        ans = 1;
    }
    return ans;
}

static bool
makedirs_cleaned(char *path, int mode, struct stat *buffer) {
    if (stat(path, buffer) == 0) {
        if (S_ISDIR(buffer->st_mode)) return true;
        errno = ENOTDIR;
        return false;
    }
    if (errno == ENOTDIR) return false;
    char *p = strrchr(path, '/');
    if (p && p > path) {
        p[0] = 0;
        bool parent_created = makedirs_cleaned(path, mode, buffer);
        p[0] = '/';
        if (!parent_created) return false;
    }
    // Now parent exists
    return mkdir(path, mode) == 0;
}

static bool
makedirs(const char *path, int mode) {
    struct stat buffer;
    char pbuf[PATH_MAX];
    lexical_absolute_path(path, pbuf, sizeof(pbuf));
    return makedirs_cleaned(pbuf, mode, &buffer);
}

static bool
is_dir_ok_for_config(char *q, size_t qsz, const char *name) {
    size_t len = strlen(q);
    int n = snprintf(q + len, qsz - len, "/%s/kitty.conf", name);
    if (n < 0 || (size_t)n >= qsz - len) return false;
    if (access(q, F_OK) != 0) return false;
    q[len + 1 + strlen(name)] = 0;
    return access(q, W_OK) == 0;
}

static bool
find_existing_config_dir(const char *name, char *output, size_t outputsz) {
    const char *q;
    char buf1[PATH_MAX], buf2[PATH_MAX];
#define check_and_ret(x)                                          \
    if (x && x[0]) {                                              \
        expand_tilde(x, buf1, sizeof(buf1));                      \
        lexical_absolute_path(buf1, output, outputsz);            \
        if (is_dir_ok_for_config(output, outputsz, name)) return true; \
    }
    q = getenv("XDG_CONFIG_HOME");
    check_and_ret(q);
    check_and_ret("~/.config");
#ifdef __APPLE__
    check_and_ret("~/Library/Preferences");
#endif
    q = getenv("XDG_CONFIG_DIRS");
    if (q && q[0]) {
        safe_snprintf(buf2, sizeof(buf2), "%s", q);
        char *s, *token = strtok_r(buf2, ":", &s);
        while (token) {
            check_and_ret(token);
            token = strtok_r(NULL, ":", &s);
        }
    }
    return false;
#undef check_and_ret
}

static bool copy_config_failed = false;

static void
report_copy_failure(const char *path) {
    if (!copy_config_failed) fprintf(stderr, BRAND_NAME ": could not copy %s: %s\n", path, strerror(errno));
    copy_config_failed = true;
}

static void
copy_config_file(const char *src, const char *dest, mode_t mode) {
    int in = open(src, O_RDONLY | O_CLOEXEC);
    if (in < 0) { report_copy_failure(src); return; }
    int out = open(dest, O_WRONLY | O_CREAT | O_EXCL | O_CLOEXEC, mode & 07777);
    if (out < 0) {
        if (errno != EEXIST) report_copy_failure(dest);  // existing files are kept
        close(in);
        return;
    }
    char buf[16 * 1024];
    ssize_t n;
    while ((n = read(in, buf, sizeof(buf))) != 0) {
        if (n < 0) {
            if (errno == EINTR) continue;
            report_copy_failure(src);
            break;
        }
        for (ssize_t written = 0; written < n;) {
            ssize_t w = write(out, buf + written, n - written);
            if (w < 0) {
                if (errno == EINTR) continue;
                report_copy_failure(dest);
                close(in); close(out);
                return;
            }
            written += w;
        }
    }
    close(in); close(out);
}

// Relative link targets that leave the copied tree (root) are made absolute,
// so they still reach the same file from the new location.
static void
copy_config_link(const char *src_dir, const char *root, const char *target, const char *dest) {
    char resolved[PATH_MAX], joined[PATH_MAX];
    const char *final_target = target;
    if (target[0] != '/') {
        int n = snprintf(joined, sizeof(joined), "%s/%s", src_dir, target);
        if (n > 0 && (size_t)n < sizeof(joined)) {
            lexical_absolute_path(joined, resolved, sizeof(resolved));
            size_t rlen = strlen(root);
            if (!(strncmp(resolved, root, rlen) == 0 && (resolved[rlen] == '/' || resolved[rlen] == 0))) final_target = resolved;
        }
    }
    if (symlink(final_target, dest) != 0 && errno != EEXIST) report_copy_failure(dest);
}

static void
copy_config_tree(const char *src, const char *dest, const char *root) {
    DIR *d = opendir(src);
    if (!d) { report_copy_failure(src); return; }
    struct dirent *e;
    char s[PATH_MAX], t[PATH_MAX], link[PATH_MAX];
    struct stat st;
    while ((e = readdir(d))) {
        if (strcmp(e->d_name, ".") == 0 || strcmp(e->d_name, "..") == 0) continue;
        int n1 = snprintf(s, sizeof(s), "%s/%s", src, e->d_name), n2 = snprintf(t, sizeof(t), "%s/%s", dest, e->d_name);
        if (n1 < 0 || (size_t)n1 >= sizeof(s) || n2 < 0 || (size_t)n2 >= sizeof(t)) { errno = ENAMETOOLONG; report_copy_failure(s); continue; }
        if (lstat(s, &st) != 0) { report_copy_failure(s); continue; }
        if (S_ISLNK(st.st_mode)) {
            ssize_t len = readlink(s, link, sizeof(link) - 1);
            if (len < 0) { report_copy_failure(s); continue; }
            link[len] = 0;
            copy_config_link(src, root, link, t);
        } else if (S_ISDIR(st.st_mode)) {
            if (mkdir(t, st.st_mode & 07777) != 0 && errno != EEXIST) { report_copy_failure(t); continue; }
            copy_config_tree(s, t, root);
        } else if (S_ISREG(st.st_mode)) {
            copy_config_file(s, t, st.st_mode);
        }
    }
    closedir(d);
}

// Copies the kitty config dir into the stand config dir, once: a marker file
// records that it was done (or attempted), so deleting kitty.conf later or a
// failed copy does not cause it to be copied again.
static void
migrate_kitty_config(const char *dest) {
    char kdir[PATH_MAX], real[PATH_MAX], path[PATH_MAX];
    int n = snprintf(path, sizeof(path), "%s/kitty.conf", dest);
    if (n < 0 || (size_t)n >= sizeof(path) || access(path, F_OK) == 0) return;
    n = snprintf(path, sizeof(path), "%s/.migrated-from-kitty", dest);
    if (n < 0 || (size_t)n >= sizeof(path) || access(path, F_OK) == 0) return;
    if (!find_existing_config_dir("kitty", kdir, sizeof(kdir))) return;
    if (!realpath(kdir, real)) { report_copy_failure(kdir); return; }
    if (!makedirs(dest, 0755)) { report_copy_failure(dest); return; }
    copy_config_tree(real, dest, real);
    int fd = open(path, O_WRONLY | O_CREAT | O_CLOEXEC, 0644);
    if (fd > -1) close(fd);
}

static bool
get_config_dir(char *output, size_t outputsz) {
    const char *q;
    char buf1[PATH_MAX], buf2[PATH_MAX];
    q = getenv("KITTY_CONFIG_DIRECTORY");
    if (q && q[0]) {
        expand_tilde(q, buf1, sizeof(buf1));
        lexical_absolute_path(buf1, output, outputsz);
        return true;
    }
    if (find_existing_config_dir(BRAND_NAME, output, outputsz)) return true;
    q = getenv("XDG_CONFIG_HOME");
    if (!q || !q[0]) q = "~/.config";
    expand_tilde(q, buf1, sizeof(buf1));
    lexical_absolute_path(buf1, buf2, sizeof(buf2));
    safe_snprintf(output, outputsz, "%s/%s", buf2, BRAND_NAME);
    migrate_kitty_config(output);
    if (makedirs(output, 0755)) return true;
    return false;
}


static ssize_t
safe_read_stream(void *ptr, size_t size, FILE *stream) {
    errno = 0;
    ssize_t total = 0, bytes_to_read = size;
    while (total < bytes_to_read) {
        size_t n = fread((char *)ptr + total, 1, bytes_to_read - total, stream);
        if (n > 0) total += n;
        else {
            if (!ferror(stream)) break; // eof
            if (errno != EINTR) return -1;
            clearerr(stream);
        }
    }
    return total;
}

static char *
read_full_file(const char *filename, size_t *sz) {
    FILE *file = NULL;
    errno = EINTR;
    while (file == NULL && errno == EINTR) file = fopen(filename, "rb");
    if (!file) return NULL;
    fseek(file, 0, SEEK_END);
    unsigned long file_size = ftell(file);
    rewind(file);
    char *buffer = (char *)malloc(file_size + 1); // +1 for the null terminator
    if (!buffer) {
        errno = EINTR;
        while (errno == EINTR && fclose(file) != 0);
        errno = ENOMEM;
        return NULL;
    }
    ssize_t q = safe_read_stream(buffer, file_size, file);
    int saved = errno;
    errno = EINTR;
    while (errno == EINTR && fclose(file) != 0);
    errno = saved;
    if (q < 0) {
        free(buffer);
        buffer = NULL;
        if (sz) *sz = 0;
    } else {
        if (sz) { *sz = q; }
        buffer[q] = 0;
    }
    return buffer;
}
