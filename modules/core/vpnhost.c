// vpnhost — client/server for host-side VPN cgroup selection.
//
// The client (run inside Steam's FHS/bwrap sandbox or from a shell) asks the
// root daemon in vpn-cgroups.service to move the calling process into the
// marked cgroup, then execs the requested command. Steam's sandbox has
// no_new_privs set and no capabilities, so a setuid helper cannot work there;
// the daemon performs the privileged cgroup write on the client's behalf.
#define _GNU_SOURCE
#include <ctype.h>
#include <errno.h>
#include <fcntl.h>
#include <getopt.h>
#include <limits.h>
#include <pwd.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/socket.h>
#include <sys/stat.h>
#include <sys/syscall.h>
#include <sys/time.h>
#include <sys/types.h>
#include <sys/un.h>
#include <unistd.h>

#ifndef SO_PEERPIDFD
#define SO_PEERPIDFD 77
#endif

#ifndef SYS_pidfd_send_signal
#define SYS_pidfd_send_signal 424
#endif

#define CGROOT "/sys/fs/cgroup/system.slice/vpn-cgroups.service"
#define ON_DIR CGROOT "/on"
#define SOCK_DIR "/run/vpnhost"
#define SOCK_PATH SOCK_DIR "/sock"
#define LINE_MAX_LEN 256

static uid_t allowed_uid;

_Static_assert(sizeof(SOCK_PATH) <= sizeof(((struct sockaddr_un *)0)->sun_path), "SOCK_PATH too long");

static _Noreturn void fail(const char *what) {
  perror(what);
  exit(1);
}

static _Noreturn void usage(const char *prog) {
  fprintf(stderr, "usage: %s [--name NAME] CMD [ARGS...]\n", prog);
  exit(2);
}

static void log_err(const char *what, int err) {
  fprintf(stderr, "vpnhost: %s: %s\n", what, strerror(err));
}

static void fill_addr(struct sockaddr_un *sa) {
  memset(sa, 0, sizeof(*sa));
  sa->sun_family = AF_UNIX;
  memcpy(sa->sun_path, SOCK_PATH, sizeof(SOCK_PATH));
}

static int valid_name(const char *s) {
  size_t n;
  if (!s)
    return 0;
  n = strlen(s);
  if (n == 0 || n > 64)
    return 0;
  if (strcmp(s, ".") == 0 || strcmp(s, "..") == 0)
    return 0;
  for (; *s; s++)
    if (!(isalnum((unsigned char)*s) || *s == '.' || *s == '_' || *s == '-'))
      return 0;
  return 1;
}

static int mkdir_ok(const char *path) {
  if (mkdir(path, 0755) < 0) {
    if (errno == EEXIST)
      return 0;
    return -1;
  }
  return 0;
}

static int send_msg(int fd, const char *buf, size_t len) {
  ssize_t n;
  do {
    n = send(fd, buf, len, MSG_NOSIGNAL);
  } while (n < 0 && errno == EINTR);
  if (n < 0)
    return -1;
  if ((size_t)n != len) {
    errno = EIO;
    return -1;
  }
  return 0;
}

static int write_pid(const char *cgpath, pid_t pid) {
  char file[PATH_MAX];
  char buf[32];
  ssize_t w;
  int fd, n;

  if (snprintf(file, sizeof(file), "%s/cgroup.procs", cgpath) >= (int)sizeof(file)) {
    errno = ENAMETOOLONG;
    return -1;
  }
  fd = open(file, O_WRONLY | O_CLOEXEC);
  if (fd < 0)
    return -1;
  n = snprintf(buf, sizeof(buf), "%d\n", (int)pid);
  do {
    w = write(fd, buf, (size_t)n);
  } while (w < 0 && errno == EINTR);
  if (w != n) {
    int e = (w < 0) ? errno : EIO;
    close(fd);
    errno = e;
    return -1;
  }
  if (close(fd) < 0)
    return -1;
  return 0;
}

static void default_name(char **cmd, char *out, size_t outsz) {
  const char *e = getenv("SteamAppId");
  const char *base, *slash;
  size_t j = 0;

  if (e && *e) {
    const char *p;
    int digits = 1;
    size_t len = strlen(e);
    for (p = e; *p; p++)
      if (!isdigit((unsigned char)*p)) {
        digits = 0;
        break;
      }
    if (digits && len > 0 && len <= 20) {
      snprintf(out, outsz, "steam-%s", e);
      return;
    }
  }

  base = cmd[0];
  slash = strrchr(base, '/');
  if (slash)
    base = slash + 1;
  for (; *base && j + 1 < outsz && j < 64; base++) {
    unsigned char c = (unsigned char)*base;
    out[j++] = (isalnum(c) || c == '.' || c == '_' || c == '-') ? (char)c : '_';
  }
  out[j] = '\0';
  if (!valid_name(out))
    snprintf(out, outsz, "default");
}

/* ---------- daemon ---------- */

static int pid_alive(int pidfd) {
  if (syscall(SYS_pidfd_send_signal, pidfd, 0, NULL, 0) == 0)
    return 1;
  return errno == EPERM;
}

static void send_reply(int fd, const char *msg) {
  (void)send_msg(fd, msg, strlen(msg));
}

static void handle_client(int fd) {
  struct ucred cred;
  socklen_t clen = sizeof(cred);
  struct timeval tv = { 2, 0 };
  int pidfd = -1;
  socklen_t plen = sizeof(pidfd);
  char name[LINE_MAX_LEN];
  char dir[PATH_MAX];
  ssize_t n;
  int err;

  setsockopt(fd, SOL_SOCKET, SO_RCVTIMEO, &tv, sizeof(tv));
  do {
    n = recv(fd, name, sizeof(name) - 1, 0);
  } while (n < 0 && errno == EINTR);
  if (n <= 0) {
    log_err("recv request", n < 0 ? errno : EPIPE);
    send_reply(fd, "ERR recv\n");
    return;
  }
  if (getsockopt(fd, SOL_SOCKET, SO_PEERCRED, &cred, &clen) < 0 || clen != sizeof(cred)) {
    log_err("SO_PEERCRED", errno);
    send_reply(fd, "ERR peercred\n");
    return;
  }
  if (cred.pid <= 0) {
    log_err("peer pid", EINVAL);
    send_reply(fd, "ERR peerpid\n");
    return;
  }
  if (cred.uid != 0 && cred.uid != allowed_uid) {
    log_err("peer uid", EPERM);
    send_reply(fd, "ERR peeruid\n");
    return;
  }
  if (getsockopt(fd, SOL_SOCKET, SO_PEERPIDFD, &pidfd, &plen) < 0 || plen != sizeof(pidfd) || pidfd < 0) {
    log_err("SO_PEERPIDFD", errno);
    if (pidfd >= 0)
      close(pidfd);
    send_reply(fd, "ERR peerpidfd\n");
    return;
  }
  name[n] = '\0';
  if (name[n - 1] != '\n') {
    log_err("request framing", EPROTO);
    send_reply(fd, "ERR framing\n");
    goto out;
  }
  name[n - 1] = '\0';

  if (!valid_name(name)) {
    log_err("bad cgroup name", EINVAL);
    send_reply(fd, "ERR bad name\n");
    goto out;
  }
  if (!pid_alive(pidfd)) {
    log_err("peer exited", ESRCH);
    send_reply(fd, "ERR peer-exited\n");
    goto out;
  }
  if (snprintf(dir, sizeof(dir), "%s/%s", ON_DIR, name) >= (int)sizeof(dir)) {
    log_err("cgroup path", ENAMETOOLONG);
    send_reply(fd, "ERR cgroup path\n");
    goto out;
  }
  if (mkdir_ok(dir) < 0) {
    err = errno;
    log_err("mkdir cgroup", err);
    send_reply(fd, "ERR cgroup mkdir\n");
    goto out;
  }
  if (write_pid(dir, cred.pid) < 0) {
    err = errno;
    log_err("move pid", err);
    send_reply(fd, "ERR cgroup move\n");
    goto out;
  }
  if (!pid_alive(pidfd)) {
    log_err("peer exited after move", ESRCH);
    send_reply(fd, "ERR peer-exited\n");
    goto out;
  }
  send_reply(fd, "OK\n");

out:
  close(pidfd);
}

static int run_daemon(const char *user) {
  struct passwd *pw = getpwnam(user);
  struct sockaddr_un sa;
  struct stat st;
  int s;

  if (!pw) {
    fprintf(stderr, "vpnhost: unknown user %s\n", user);
    return 1;
  }
  if (stat(ON_DIR, &st) < 0) {
    log_err("stat " ON_DIR, errno);
    return 1;
  }
  if (!S_ISDIR(st.st_mode)) {
    log_err("not a directory " ON_DIR, ENOTDIR);
    return 1;
  }
  allowed_uid = pw->pw_uid;
  if (mkdir_ok(SOCK_DIR) < 0)
    fail(SOCK_DIR);
  if (chmod(SOCK_DIR, 0755) < 0)
    fail("chmod " SOCK_DIR);
  unlink(SOCK_PATH);
  s = socket(AF_UNIX, SOCK_SEQPACKET | SOCK_CLOEXEC, 0);
  if (s < 0)
    fail("socket");
  fill_addr(&sa);
  {
    mode_t old_mask = umask(0177);
    if (bind(s, (struct sockaddr *)&sa, sizeof(sa)) < 0)
      fail("bind");
    umask(old_mask);
  }
  if (chown(SOCK_PATH, pw->pw_uid, pw->pw_gid) < 0)
    fail("chown socket");
  if (chmod(SOCK_PATH, 0600) < 0)
    fail("chmod socket");
  if (listen(s, 64) < 0)
    fail("listen");

  for (;;) {
    int e;
    int c = accept4(s, NULL, NULL, SOCK_CLOEXEC);
    if (c < 0) {
      e = errno;
      if (e == EINTR || e == EAGAIN || e == ECONNABORTED)
        continue;
      if (e == EMFILE || e == ENFILE || e == ENOBUFS || e == ENOMEM) {
        log_err("accept", e);
        sleep(1);
        continue;
      }
      errno = e;
      fail("accept");
    }
    handle_client(c);
    close(c);
  }
}

/* ---------- client ---------- */

static int request(const char *req, char *resp, size_t resp_sz) {
  struct sockaddr_un sa;
  struct timeval tv = { 5, 0 };
  ssize_t n;
  int e, fd;

  fd = socket(AF_UNIX, SOCK_SEQPACKET | SOCK_CLOEXEC, 0);
  if (fd < 0) {
    log_err("socket", errno);
    return -1;
  }
  setsockopt(fd, SOL_SOCKET, SO_RCVTIMEO, &tv, sizeof(tv));
  fill_addr(&sa);
  if (connect(fd, (struct sockaddr *)&sa, sizeof(sa)) < 0) {
    e = errno;
    close(fd);
    fprintf(stderr, "vpnhost: cannot connect to %s: %s (is vpn-cgroups.service running?)\n",
            SOCK_PATH, strerror(e));
    return -1;
  }
  if (send_msg(fd, req, strlen(req)) < 0) {
    e = errno;
    close(fd);
    log_err("send request", e);
    return -1;
  }
  do {
    n = recv(fd, resp, resp_sz - 1, 0);
  } while (n < 0 && errno == EINTR);
  if (n <= 0) {
    e = (n < 0) ? errno : EPIPE;
    close(fd);
    log_err("recv reply", e);
    return -1;
  }
  close(fd);
  resp[n] = '\0';
  {
    char *nl = strchr(resp, '\n');
    if (nl)
      *nl = '\0';
  }
  if (strcmp(resp, "OK") == 0)
    return 0;
  if (strncmp(resp, "ERR ", 4) == 0)
    fprintf(stderr, "vpnhost: %s\n", resp + 4);
  else
    fprintf(stderr, "vpnhost: unexpected reply: %s\n", resp[0] ? resp : "(empty)");
  return -1;
}

int main(int argc, char **argv) {
  static const struct option longopts[] = {
    { "name", required_argument, NULL, 'n' },
    { NULL, 0, NULL, 0 },
  };
  char req[LINE_MAX_LEN], resp[LINE_MAX_LEN];
  const char *name = NULL;
  char auto_name[96];
  int cmd_idx, opt, err;

  if (argc >= 2 && strcmp(argv[1], "--daemon") == 0) {
    if (argc == 4 && strcmp(argv[2], "--user") == 0)
      return run_daemon(argv[3]);
    usage(argv[0]);
  }

  while ((opt = getopt_long(argc, argv, "+n:", longopts, NULL)) != -1) {
    if (opt == 'n')
      name = optarg;
    else
      usage(argv[0]);
  }
  cmd_idx = optind;
  if (cmd_idx >= argc)
    usage(argv[0]);
  if (!name) {
    default_name(&argv[cmd_idx], auto_name, sizeof(auto_name));
    name = auto_name;
  }
  if (!valid_name(name)) {
    fprintf(stderr, "vpnhost: invalid cgroup name (use [A-Za-z0-9._-], <=64 chars)\n");
    return 2;
  }
  if (snprintf(req, sizeof(req), "%s\n", name) >= (int)sizeof(req))
    return 2;
  if (request(req, resp, sizeof(resp)) < 0)
    return 1;

  /* Keep Steam's launch wrapper from moving the game into its own systemd
   * scope, which would take it back out of the marked cgroup. */
  setenv("STEAM_LAUNCH_WRAPPER_SCOPE", "0", 1);
  setenv("PRESSURE_VESSEL_SYSTEMD_SCOPE", "0", 1);

  execvp(argv[cmd_idx], &argv[cmd_idx]);
  err = errno;
  fprintf(stderr, "vpnhost: execvp %s: %s\n", argv[cmd_idx], strerror(err));
  return err == ENOENT ? 127 : 126;
}
