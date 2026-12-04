// Small C helpers for the libghostty `pty` V module. fork/exec happens here so
// that no V runtime code (GC, threads) runs in the child between fork and exec.
#ifndef LIBGHOSTTY_V_PTY_HELPER_H
#define LIBGHOSTTY_V_PTY_HELPER_H

#include <errno.h>
#include <fcntl.h>
#include <poll.h>
#include <signal.h>
#include <stdlib.h>
#include <string.h>
#include <sys/ioctl.h>
#include <sys/types.h>
#include <sys/wait.h>
#include <termios.h>
#include <unistd.h>
extern char** environ;

// POSIX pseudo-terminal functions, declared here because the system headers
// only show them with _XOPEN_SOURCE, which V's generated C doesn't set.
int posix_openpt(int flags);
int grantpt(int fd);
int unlockpt(int fd);
char* ptsname(int fd);
#ifdef __linux__
int ptsname_r(int fd, char* buf, size_t len);
#endif

// libghostty_v_pty_open_master opens a pseudo-terminal master, close-on-exec
// from the start where the system allows it, so a process another thread
// starts meanwhile can't inherit it (forkpty can't promise that).
static int libghostty_v_pty_open_master(void) {
    int m;
#ifdef O_CLOEXEC
    m = posix_openpt(O_RDWR | O_NOCTTY | O_CLOEXEC);
    if (m >= 0 || errno != EINVAL) return m;
#endif
    // macOS rejects O_CLOEXEC here: set it right after opening instead.
    m = posix_openpt(O_RDWR | O_NOCTTY);
    if (m >= 0) fcntl(m, F_SETFD, FD_CLOEXEC);
    return m;
}

// Spawn argv[0] with argv/envp (envp NULL = inherit) in a new pseudo-terminal
// of cols x rows cells. On success returns the child pid and stores the master
// fd (close-on-exec, non-blocking) in *out_fd; on failure returns -errno.
static int libghostty_v_pty_spawn(char* const* argv, char* const* envp, const char* cwd,
                                  unsigned short cols, unsigned short rows,
                                  unsigned short width_px, unsigned short height_px,
                                  int* out_fd) {
    struct winsize ws;
    memset(&ws, 0, sizeof(ws));
    ws.ws_col = cols;
    ws.ws_row = rows;
    ws.ws_xpixel = width_px;
    ws.ws_ypixel = height_px;

    int master = libghostty_v_pty_open_master();
    if (master < 0) return -errno;
    int slave = -1, err = 0;
    const char* name = NULL;
#ifdef __linux__
    char name_buf[128]; // ptsname's static buffer would race between threads
    if (grantpt(master) == 0 && unlockpt(master) == 0 && ptsname_r(master, name_buf, sizeof(name_buf)) == 0)
        name = name_buf;
#else
    if (grantpt(master) == 0 && unlockpt(master) == 0) name = ptsname(master);
#endif
    if (!name) {
        err = errno ? errno : ENOTTY;
    } else if ((slave = open(name, O_RDWR | O_NOCTTY | O_CLOEXEC)) < 0) {
        err = errno;
    } else if (ioctl(slave, TIOCSWINSZ, &ws) != 0) {
        err = errno;
    }
    pid_t pid = err ? -1 : fork();
    if (!err && pid < 0) err = errno;
    if (err) {
        if (slave >= 0) close(slave);
        close(master);
        return -err;
    }
    if (pid == 0) {
        // child: a new session with the terminal as its controlling terminal
        // and stdin/stdout/stderr, as forkpty would set up.
        setsid();
        ioctl(slave, TIOCSCTTY, 0);
        dup2(slave, 0);
        dup2(slave, 1);
        dup2(slave, 2);
        if (slave > 2) close(slave);
        // Restore default signal handling, then exec. Signals the parent
        // ignores or blocks (SIGHUP under nohup, say) would otherwise stay
        // ignored or blocked in the program, so free()'s SIGHUP and kill()'s
        // SIGTERM couldn't stop it.
        int sigs[] = { SIGINT, SIGQUIT, SIGPIPE, SIGCHLD, SIGHUP, SIGTERM, SIGTSTP, SIGTTIN, SIGTTOU };
        for (size_t i = 0; i < sizeof(sigs) / sizeof(sigs[0]); i++) signal(sigs[i], SIG_DFL);
        sigset_t none;
        sigemptyset(&none);
        sigprocmask(SIG_SETMASK, &none, NULL);
        if (cwd && cwd[0] && chdir(cwd) != 0) _exit(126);
        if (envp) environ = (char**)envp; // execvp searches PATH from this env
        execvp(argv[0], argv);
        _exit(127);
    }
    close(slave);
    // Non-blocking, so a large write can't stall while the child waits for
    // its own output to be read (see libghostty_v_pty_write_some).
    fcntl(master, F_SETFL, fcntl(master, F_GETFL) | O_NONBLOCK);
    *out_fd = master;
    return (int)pid;
}

// Wait up to timeout_ms (-1 = forever) for fd to become readable, and also
// writable when want_write is set. Returns a mask (1 = readable or hung up,
// 2 = writable), 0 on timeout, or -errno on error. A signal ends the wait
// with -EINTR, so the caller can wait again for the time that is left
// rather than for the whole timeout.
static int libghostty_v_pty_poll(int fd, int timeout_ms, int want_write) {
    struct pollfd p = { .fd = fd, .events = POLLIN | (want_write ? POLLOUT : 0) };
    int r = poll(&p, 1, timeout_ms);
    if (r < 0) return -errno;
    if (r == 0) return 0;
    // A closed descriptor is an error, not "readable": reporting it as
    // readable would make the caller read it, or poll it again forever.
    if (p.revents & POLLNVAL) return -EBADF;
    int mask = 0;
    if (p.revents & (POLLIN | POLLHUP | POLLERR)) mask |= 1;
    if (p.revents & POLLOUT) mask |= 2;
    return mask;
}

// Read up to len bytes. Returns bytes read, 0 at EOF (child closed the
// terminal), -EAGAIN when nothing is available yet, or -errno. EIO from the
// master also means the child is gone.
static long libghostty_v_pty_read(int fd, unsigned char* buf, size_t len) {
    ssize_t n;
    do { n = read(fd, buf, len); } while (n < 0 && errno == EINTR);
    if (n < 0) return errno == EIO ? 0 : -errno;
    return (long)n;
}

// Write as much of buf as the child can take now, without blocking. Returns
// the number of bytes written (0 when it can take none yet), or -errno.
static long libghostty_v_pty_write_some(int fd, const unsigned char* buf, size_t len) {
    size_t done = 0;
    while (done < len) {
        ssize_t n = write(fd, buf + done, len - done);
        if (n < 0) {
            if (errno == EINTR) continue;
            if (errno == EAGAIN || errno == EWOULDBLOCK) break;
            return -errno;
        }
        done += (size_t)n;
    }
    return (long)done;
}

static int libghostty_v_pty_resize(int fd, unsigned short cols, unsigned short rows,
                                   unsigned short width_px, unsigned short height_px) {
    struct winsize ws;
    memset(&ws, 0, sizeof(ws));
    ws.ws_col = cols;
    ws.ws_row = rows;
    ws.ws_xpixel = width_px;
    ws.ws_ypixel = height_px;
    return ioctl(fd, TIOCSWINSZ, &ws) == 0 ? 0 : -errno;
}

// Reap the child. block=0 polls. Returns 1 and stores the exit status
// (exit code, or 128+signal) when it has exited, 0 if still running,
// or -errno. ECHILD (something else already reaped it, or SIGCHLD is
// ignored) counts as exited with status -1, so the caller never signals
// that pid again: it may already belong to another process.
static int libghostty_v_pty_wait(int pid, int block, int* out_status) {
    int status = 0;
    pid_t r;
    do { r = waitpid((pid_t)pid, &status, block ? 0 : WNOHANG); } while (r < 0 && errno == EINTR);
    if (r < 0 && errno == ECHILD) { *out_status = -1; return 1; }
    if (r < 0) return -errno;
    if (r == 0) return 0;
    if (WIFEXITED(status)) *out_status = WEXITSTATUS(status);
    else if (WIFSIGNALED(status)) *out_status = 128 + WTERMSIG(status);
    else *out_status = -1;
    return 1;
}

#endif
