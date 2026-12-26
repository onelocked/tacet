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
#include <limits.h>
#include <pwd.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/socket.h>
#include <sys/stat.h>
#include <sys/time.h>
#include <sys/types.h>
#include <sys/un.h>
#include <unistd.h>

#define CGROOT "/sys/fs/cgroup/system.slice/vpn-cgroups.service"
#define ON_DIR CGROOT "/on"
#define SOCK_DIR "/run/vpnhost"
#define SOCK_PATH SOCK_DIR "/sock"
#define LINE_MAX_LEN 256

static void fail(const char *what) {
  perror(what);
  exit(1);
}

static void usage(const char *prog) {
  fprintf(stderr, "usage: %s [--name NAME] CMD [ARGS...]\n", prog);
  exit(2);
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

static int write_all(int fd, const char *buf, size_t len) {
  size_t off = 0;
  while (off < len) {
    ssize_t n = write(fd, buf + off, len - off);
    if (n < 0) {
      if (errno == EINTR)
        continue;
      return -1;
    }
    off += (size_t)n;
  }
  return 0;
}

static int write_pid(const char *cgpath, pid_t pid) {
  char file[PATH_MAX];
  char buf[32];
  int fd, n;

  if (snprintf(file, sizeof(file), "%s/cgroup.procs", cgpath) >= (int)sizeof(file)) {
    errno = ENAMETOOLONG;
    return -1;
  }
  fd = open(file, O_WRONLY | O_CLOEXEC);
  if (fd < 0)
    return -1;
  n = snprintf(buf, sizeof(buf), "%d\n", (int)pid);
  if (write_all(fd, buf, (size_t)n) < 0) {
    int e = errno;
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
  if (j == 0 || strcmp(out, ".") == 0 || strcmp(out, "..") == 0)
    snprintf(out, outsz, "default");
  if (!valid_name(out))
    snprintf(out, outsz, "default");
}

/* ---------- daemon ---------- */

static void send_reply(int fd, const char *msg) {
  (void)write_all(fd, msg, strlen(msg));
}

static void handle_client(int fd) {
  struct ucred cred;
  socklen_t clen = sizeof(cred);
  struct timeval tv = { 2, 0 };
  char name[LINE_MAX_LEN];
  char dir[PATH_MAX];
  size_t used = 0;
  char *nl;

  setsockopt(fd, SOL_SOCKET, SO_RCVTIMEO, &tv, sizeof(tv));
  if (getsockopt(fd, SOL_SOCKET, SO_PEERCRED, &cred, &clen) < 0 || clen != sizeof(cred)) {
    send_reply(fd, "ERR peercred\n");
    return;
  }
  while (used + 1 < sizeof(name)) {
    ssize_t n = read(fd, name + used, sizeof(name) - 1 - used);
    if (n < 0) {
      if (errno == EINTR)
        continue;
      break;
    }
    if (n == 0)
      break;
    used += (size_t)n;
    if (memchr(name, '\n', used))
      break;
  }
  name[used] = '\0';
  nl = strchr(name, '\n');
  if (nl)
    *nl = '\0';

  if (!valid_name(name)) {
    send_reply(fd, "ERR bad name\n");
    return;
  }
  if (mkdir_ok(ON_DIR) < 0) {
    send_reply(fd, "ERR cgroup dir\n");
    return;
  }
  if (snprintf(dir, sizeof(dir), "%s/%s", ON_DIR, name) >= (int)sizeof(dir) || mkdir_ok(dir) < 0) {
    send_reply(fd, "ERR cgroup mkdir\n");
    return;
  }
  if (write_pid(dir, cred.pid) < 0) {
    send_reply(fd, "ERR cgroup move\n");
    return;
  }
  send_reply(fd, "OK\n");
}

static int run_daemon(const char *user) {
  struct passwd *pw = getpwnam(user);
  struct sockaddr_un sa;
  int s;

  if (!pw) {
    fprintf(stderr, "vpnhost: unknown user %s\n", user);
    return 1;
  }
  if (mkdir_ok(SOCK_DIR) < 0)
    fail(SOCK_DIR);
  unlink(SOCK_PATH);
  s = socket(AF_UNIX, SOCK_STREAM | SOCK_CLOEXEC, 0);
  if (s < 0)
    fail("socket");
  memset(&sa, 0, sizeof(sa));
  sa.sun_family = AF_UNIX;
  if (strlen(SOCK_PATH) >= sizeof(sa.sun_path)) {
    fprintf(stderr, "vpnhost: socket path too long\n");
    return 1;
  }
  strcpy(sa.sun_path, SOCK_PATH);
  if (bind(s, (struct sockaddr *)&sa, sizeof(sa)) < 0)
    fail("bind");
  if (chown(SOCK_PATH, pw->pw_uid, pw->pw_gid) < 0)
    fail("chown socket");
  if (chmod(SOCK_PATH, 0600) < 0)
    fail("chmod socket");
  if (listen(s, 64) < 0)
    fail("listen");

  for (;;) {
    int c = accept4(s, NULL, NULL, SOCK_CLOEXEC);
    if (c < 0) {
      if (errno == EINTR)
        continue;
      fail("accept");
    }
    handle_client(c);
    close(c);
  }
}

/* ---------- client ---------- */

static int request(const char *req, char *resp, size_t resp_sz) {
  struct sockaddr_un sa;
  size_t used = 0;
  ssize_t n;
  int fd;

  fd = socket(AF_UNIX, SOCK_STREAM | SOCK_CLOEXEC, 0);
  if (fd < 0) {
    fprintf(stderr, "vpnhost: socket: %s\n", strerror(errno));
    return -1;
  }
  memset(&sa, 0, sizeof(sa));
  sa.sun_family = AF_UNIX;
  if (strlen(SOCK_PATH) >= sizeof(sa.sun_path)) {
    close(fd);
    fprintf(stderr, "vpnhost: socket path too long\n");
    return -1;
  }
  strcpy(sa.sun_path, SOCK_PATH);
  if (connect(fd, (struct sockaddr *)&sa, sizeof(sa)) < 0) {
    int e = errno;
    close(fd);
    fprintf(stderr, "vpnhost: cannot connect to %s: %s (is vpn-cgroups.service running?)\n",
            SOCK_PATH, strerror(e));
    return -1;
  }
  if (write_all(fd, req, strlen(req)) < 0) {
    int e = errno;
    close(fd);
    fprintf(stderr, "vpnhost: send request: %s\n", strerror(e));
    return -1;
  }
  while (used + 1 < resp_sz) {
    n = read(fd, resp + used, resp_sz - 1 - used);
    if (n < 0) {
      if (errno == EINTR)
        continue;
      break;
    }
    if (n == 0)
      break;
    used += (size_t)n;
    if (memchr(resp, '\n', used))
      break;
  }
  close(fd);
  resp[used] = '\0';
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
  char req[LINE_MAX_LEN], resp[LINE_MAX_LEN];
  const char *name = NULL;
  char auto_name[96];
  int cmd_idx = 1;

  if (argc == 4 && strcmp(argv[1], "--daemon") == 0 && strcmp(argv[2], "--user") == 0)
    return run_daemon(argv[3]);

  if (argc >= 3 && strcmp(argv[1], "--name") == 0) {
    name = argv[2];
    cmd_idx = 3;
  }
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

  execvp(argv[cmd_idx], &argv[cmd_idx]);
  fail("execvp");
  return 1;
}
