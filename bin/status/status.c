/* portable X11 status daemon. */
#define _POSIX_C_SOURCE 200809L

#include <arpa/inet.h>
#include <ctype.h>
#include <dirent.h>
#include <errno.h>
#include <fcntl.h>
#include <netinet/in.h>
#include <poll.h>
#include <signal.h>
#include <stdbool.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/socket.h>
#include <sys/types.h>
#include <sys/wait.h>
#include <time.h>
#include <unistd.h>

#include <X11/Xlib.h>

#ifndef WPCTL_BIN
#define WPCTL_BIN "wpctl"
#endif

#define PROBE_TIMEOUT_MS   1000
#define PROBE_INTERVAL_OK  15
#define PROBE_INTERVAL_ERR 5
#define PERIPH_MAX_AGE_SEC 3600

static volatile sig_atomic_t running = 1;
static volatile sig_atomic_t woken = 0;

static void
on_term(int sig)
{
	(void)sig;
	running = 0;
}

static void
on_usr1(int sig)
{
	(void)sig;
	woken = 1;
}

static bool
read_line(const char *path, char *buf, size_t sz)
{
	FILE *fp = fopen(path, "r");
	if (!fp)
		return false;
	bool ok = fgets(buf, (int)sz, fp) != NULL;
	fclose(fp);
	if (!ok)
		return false;
	size_t n = strlen(buf);
	while (n > 0 && (buf[n - 1] == '\n' || buf[n - 1] == '\r'))
		buf[--n] = '\0';
	return true;
}

static bool
has_substr_ci(const char *hay, const char *needle)
{
	if (!*needle)
		return true;
	for (; *hay; hay++) {
		const char *h = hay, *n = needle;
		while (*h && *n &&
		       tolower((unsigned char)*h) == tolower((unsigned char)*n)) {
			h++;
			n++;
		}
		if (!*n)
			return true;
	}
	return false;
}

static bool
parse_nonneg_long(const char *s, long *out)
{
	if (!s || !isdigit((unsigned char)*s))
		return false;
	char *end = NULL;
	errno = 0;
	long v = strtol(s, &end, 10);
	if (errno != 0 || !end || *end != '\0' || v < 0)
		return false;
	*out = v;
	return true;
}

/* ---------- Network / Internet ---------- */

static bool
iface_has_carrier(const char *iface)
{
	char path[128], buf[16];
	if (strcmp(iface, "lo") == 0)
		return false;
	snprintf(path, sizeof(path), "/sys/class/net/%s/carrier", iface);
	if (read_line(path, buf, sizeof(buf)) && buf[0] == '0')
		return false;
	return true;
}

static void
scan_default_routes(bool *has_v4, bool *has_v6, char *sig, size_t sig_sz)
{
	FILE *fp;
	char line[256];
	size_t off = 0;

	*has_v4 = false;
	*has_v6 = false;
	sig[0] = '\0';

	if ((fp = fopen("/proc/net/route", "r")) != NULL) {
		if (fgets(line, sizeof(line), fp)) { /* skip header */
			while (fgets(line, sizeof(line), fp)) {
				char iface[64];
				unsigned long dest, gw, flags;
				if (sscanf(line, "%63s %lx %lx %lx", iface, &dest, &gw, &flags) == 4) {
					if (dest == 0 && (flags & 0x1UL) && iface_has_carrier(iface)) {
						*has_v4 = true;
						if (off + 1 < sig_sz) {
							int n = snprintf(sig + off, sig_sz - off, "4:%s;", iface);
							if (n > 0)
								off += ((size_t)n < sig_sz - off) ? (size_t)n : sig_sz - 1 - off;
						}
						break;
					}
				}
			}
		}
		fclose(fp);
	}

	if ((fp = fopen("/proc/net/ipv6_route", "r")) != NULL) {
		while (fgets(line, sizeof(line), fp)) {
			char dest[40], plen[8], iface[64];
			unsigned long flags;
			if (sscanf(line, "%39s %7s %*s %*s %*s %*s %*s %*s %lx %63s",
			           dest, plen, &flags, iface) == 4) {
				if (strcmp(dest, "00000000000000000000000000000000") == 0 &&
				    strcmp(plen, "00") == 0 &&
				    (flags & 0x1UL) && !(flags & 0x200UL) &&
				    iface_has_carrier(iface)) {
					*has_v6 = true;
					if (off + 1 < sig_sz) {
						int n = snprintf(sig + off, sig_sz - off, "6:%s;", iface);
						if (n > 0)
							off += ((size_t)n < sig_sz - off) ? (size_t)n : sig_sz - 1 - off;
					}
					break;
				}
			}
		}
		fclose(fp);
	}
}

static int
start_tcp_probe(int af, const char *ip, uint16_t port)
{
	int fd = socket(af, SOCK_STREAM, 0);
	if (fd < 0)
		return -1;

	int fl = fcntl(fd, F_GETFL, 0);
	if (fl < 0 || fcntl(fd, F_SETFL, fl | O_NONBLOCK) < 0) {
		close(fd);
		return -1;
	}

	int rc;
	if (af == AF_INET) {
		struct sockaddr_in sa;
		memset(&sa, 0, sizeof(sa));
		sa.sin_family = AF_INET;
		sa.sin_port = htons(port);
		if (inet_pton(AF_INET, ip, &sa.sin_addr) != 1) {
			close(fd);
			return -1;
		}
		rc = connect(fd, (struct sockaddr *)&sa, sizeof(sa));
	} else {
		struct sockaddr_in6 sa6;
		memset(&sa6, 0, sizeof(sa6));
		sa6.sin6_family = AF_INET6;
		sa6.sin6_port = htons(port);
		if (inet_pton(AF_INET6, ip, &sa6.sin6_addr) != 1) {
			close(fd);
			return -1;
		}
		rc = connect(fd, (struct sockaddr *)&sa6, sizeof(sa6));
	}

	if (rc == 0) {
		close(fd);
		return -2; /* immediate connect */
	}
	if (errno != EINPROGRESS) {
		close(fd);
		return -1;
	}
	return fd;
}

static int64_t
monotonic_ms(void)
{
	struct timespec ts;
	clock_gettime(CLOCK_MONOTONIC, &ts);
	return (int64_t)ts.tv_sec * 1000 + (int64_t)(ts.tv_nsec / 1000000);
}

static bool
probe_internet(bool has_v4, bool has_v6)
{
	static const struct {
		int af;
		const char *ip;
		uint16_t port;
	} targets[] = {
		{ AF_INET,  "1.1.1.1",              443 },
		{ AF_INET,  "9.9.9.9",              443 },
		{ AF_INET6, "2606:4700:4700::1111", 443 },
		{ AF_INET6, "2620:fe::fe",          443 },
	};

	struct pollfd pfds[4];
	int nfds = 0;
	bool online = false;

	for (size_t i = 0; i < sizeof(targets) / sizeof(targets[0]); i++) {
		if ((targets[i].af == AF_INET && !has_v4) ||
		    (targets[i].af == AF_INET6 && !has_v6))
			continue;
		int fd = start_tcp_probe(targets[i].af, targets[i].ip, targets[i].port);
		if (fd == -2) {
			online = true;
			goto done;
		}
		if (fd >= 0) {
			pfds[nfds].fd = fd;
			pfds[nfds].events = POLLOUT;
			pfds[nfds].revents = 0;
			nfds++;
		}
	}

	int active = nfds;
	long deadline = monotonic_ms() + PROBE_TIMEOUT_MS;

	while (active > 0 && running && !woken) {
		long rem = deadline - monotonic_ms();
		if (rem <= 0)
			break;
		int rc = poll(pfds, (nfds_t)nfds, (int)rem);
		if (rc < 0) {
			if (errno == EINTR)
				continue;
			break;
		}
		if (rc == 0)
			break;
		for (int i = 0; i < nfds; i++) {
			if (pfds[i].fd < 0 || pfds[i].revents == 0)
				continue;
			int err = 0;
			socklen_t len = sizeof(err);
			if (getsockopt(pfds[i].fd, SOL_SOCKET, SO_ERROR, &err, &len) == 0 &&
			    err == 0 &&
			    (pfds[i].revents & POLLOUT) &&
			    !(pfds[i].revents & (POLLERR | POLLHUP | POLLNVAL))) {
				online = true;
				goto done;
			}
			close(pfds[i].fd);
			pfds[i].fd = -1;
			active--;
		}
	}

done:
	for (int i = 0; i < nfds; i++) {
		if (pfds[i].fd >= 0)
			close(pfds[i].fd);
	}
	return online;
}

struct net_state {
	char last_sig[128];
	long last_probe_sec;
	bool last_online;
	bool probed;
};

static void
read_net(struct net_state *st, bool force_probe, char *out, size_t sz)
{
	bool has_v4 = false, has_v6 = false;
	char sig[128];

	scan_default_routes(&has_v4, &has_v6, sig, sizeof(sig));
	if (!has_v4 && !has_v6) {
		st->last_sig[0] = '\0';
		st->probed = false;
		st->last_online = false;
		snprintf(out, sz, "OFFLINE");
		return;
	}

	struct timespec ts;
	clock_gettime(CLOCK_MONOTONIC, &ts);
	long now = (long)ts.tv_sec;
	long interval = st->last_online ? PROBE_INTERVAL_OK : PROBE_INTERVAL_ERR;
	bool route_changed = strcmp(sig, st->last_sig) != 0;

	if (!st->probed || route_changed || force_probe || (now - st->last_probe_sec) >= interval) {
		bool ok = probe_internet(has_v4, has_v6);
		if (!woken && running) {
			st->last_online = ok;
			snprintf(st->last_sig, sizeof(st->last_sig), "%s", sig);
			st->last_probe_sec = now;
			st->probed = true;
		}
	}

	snprintf(out, sz, "%s", st->last_online ? "ONLINE" : "NO NET");
}

/* ---------- Audio (PipeWire / WirePlumber) ---------- */

static void
read_vol(char *out, size_t sz)
{
	int pfd[2];
	out[0] = '\0';

	if (pipe(pfd) < 0)
		return;

	pid_t pid = fork();
	if (pid < 0) {
		close(pfd[0]);
		close(pfd[1]);
		return;
	}
	if (pid == 0) {
		signal(SIGPIPE, SIG_DFL);
		int devnull = open("/dev/null", O_WRONLY);
		if (devnull >= 0) {
			dup2(devnull, STDERR_FILENO);
			if (devnull != STDERR_FILENO)
				close(devnull);
		}
		dup2(pfd[1], STDOUT_FILENO);
		close(pfd[0]);
		close(pfd[1]);
		char *argv[] = { WPCTL_BIN, "get-volume", "@DEFAULT_AUDIO_SINK@", NULL };
		execvp(WPCTL_BIN, argv);
		_exit(127);
	}

	close(pfd[1]);
	char buf[128];
	size_t total = 0;
	int64_t deadline = monotonic_ms() + 500;
	bool timed_out = false;
	while (running && total < sizeof(buf) - 1) {
		int64_t rem = deadline - monotonic_ms();
		if (rem <= 0) {
			timed_out = true;
			break;
		}
		struct pollfd fds = { .fd = pfd[0], .events = POLLIN };
		int prc = poll(&fds, 1, (int)rem);
		if (prc < 0) {
			if (errno == EINTR)
				continue;
			break;
		}
		if (prc == 0) {
			timed_out = true;
			break;
		}
		ssize_t n = read(pfd[0], buf + total, sizeof(buf) - 1 - total);
		if (n < 0) {
			if (errno == EINTR)
				continue;
			break;
		}
		if (n == 0)
			break;
		total += (size_t)n;
	}
	buf[total] = '\0';
	close(pfd[0]);

	if (timed_out || !running)
		kill(pid, SIGKILL);

	int status = 0;
	while (waitpid(pid, &status, 0) < 0 && errno == EINTR)
		;
	if (timed_out || !WIFEXITED(status) || WEXITSTATUS(status) != 0)
		return;

	if (strstr(buf, "[MUTED]") != NULL) {
		snprintf(out, sz, "muted");
		return;
	}

	const char *p = strstr(buf, "Volume:");
	if (!p)
		return;
	p += 7;
	while (*p && isspace((unsigned char)*p))
		p++;
	if (!isdigit((unsigned char)*p))
		return;

	unsigned int whole = 0, frac = 0;
	while (isdigit((unsigned char)*p)) {
		whole = whole * 10 + (unsigned int)(*p - '0');
		p++;
	}
	if (*p == '.' || *p == ',') {
		p++;
		if (isdigit((unsigned char)*p)) {
			frac = (unsigned int)(*p - '0') * 10;
			p++;
			if (isdigit((unsigned char)*p))
				frac += (unsigned int)(*p - '0');
		}
	}
	snprintf(out, sz, "SND: %u%%", whole * 100 + frac);
}

/* ---------- Memory ---------- */

static void
read_mem(char *out, size_t sz)
{
	FILE *fp = fopen("/proc/meminfo", "r");
	if (!fp) {
		snprintf(out, sz, "MEM: --%%");
		return;
	}

	unsigned long total = 0, avail = 0;
	char line[128];
	while (fgets(line, sizeof(line), fp)) {
		if (total == 0 && strncmp(line, "MemTotal:", 9) == 0)
			sscanf(line + 9, "%lu", &total);
		else if (avail == 0 && strncmp(line, "MemAvailable:", 13) == 0)
			sscanf(line + 13, "%lu", &avail);
		if (total > 0 && avail > 0)
			break;
	}
	fclose(fp);

	if (total > 0 && avail <= total)
		snprintf(out, sz, "MEM: %llu%%",
		         (unsigned long long)((100ULL * (uint64_t)(total - avail)) / (uint64_t)total));
	else
		snprintf(out, sz, "MEM: --%%");
}

/* ---------- Batteries (System & Peripherals) ---------- */

static const char *
periph_icon(const char *hint1, const char *hint2)
{
	const char *s[2] = { hint1 ? hint1 : "", hint2 ? hint2 : "" };
	for (int i = 0; i < 2; i++) {
		if (has_substr_ci(s[i], "mouse") || has_substr_ci(s[i], "pointer"))
			return "\xf3\xb0\x8d\xbd"; /* 󰍽 */
		if (has_substr_ci(s[i], "keyboard") || has_substr_ci(s[i], "kbd"))
			return "\xf3\xb0\x8c\x8c"; /* 󰌌 */
		if (has_substr_ci(s[i], "headset") || has_substr_ci(s[i], "headphone") ||
		    has_substr_ci(s[i], "audio") || has_substr_ci(s[i], "buds"))
			return "\xf3\xb0\x8b\x8b"; /* 󰋋 */
		if (has_substr_ci(s[i], "controller") || has_substr_ci(s[i], "gamepad") ||
		    has_substr_ci(s[i], "joystick") || has_substr_ci(s[i], "dualshock") ||
		    has_substr_ci(s[i], "dualsense"))
			return "\xf3\xb0\x8a\xb4"; /* 󰊴 */
	}
	return "\xf3\xb0\x82\xaf"; /* 󰂯 */
}

static void
read_bat(char *out, size_t sz)
{
	out[0] = '\0';
	DIR *dir = opendir("/sys/class/power_supply");
	if (!dir)
		return;

	struct dirent *de;
	while ((de = readdir(dir)) != NULL) {
		if (de->d_name[0] == '.')
			continue;
		char path[320], type[32], scope[32], cap_s[32], status[32];
		snprintf(path, sizeof(path), "/sys/class/power_supply/%s/type", de->d_name);
		if (!read_line(path, type, sizeof(type)) || strcmp(type, "Battery") != 0)
			continue;

		snprintf(path, sizeof(path), "/sys/class/power_supply/%s/scope", de->d_name);
		if (read_line(path, scope, sizeof(scope)) && strcmp(scope, "Device") == 0)
			continue;

		snprintf(path, sizeof(path), "/sys/class/power_supply/%s/capacity", de->d_name);
		long cap = 0;
		if (!read_line(path, cap_s, sizeof(cap_s)) || !parse_nonneg_long(cap_s, &cap))
			continue;

		snprintf(path, sizeof(path), "/sys/class/power_supply/%s/status", de->d_name);
		if (!read_line(path, status, sizeof(status)))
			status[0] = '\0';

		const char *icon;
		if (strcmp(status, "Charging") == 0)
			icon = "\xf3\xb0\x82\x84"; /* 󰂄 */
		else if (strcmp(status, "Full") == 0)
			icon = "\xf3\xb0\x81\xb9"; /* 󰁹 */
		else if (cap >= 80)
			icon = "\xf3\xb0\x81\xbf"; /* 󰁿 */
		else if (cap >= 60)
			icon = "\xf3\xb0\x81\xbe"; /* 󰁾 */
		else if (cap >= 40)
			icon = "\xf3\xb0\x81\xbd"; /* 󰁽 */
		else if (cap >= 20)
			icon = "\xf3\xb0\x81\xbc"; /* 󰁼 */
		else
			icon = "\xf3\xb0\x81\xbb"; /* 󰁻 */

		snprintf(out, sz, "%s %ld%%", icon, cap);
		break;
	}
	closedir(dir);
}

static void
append_entry(char *out, size_t sz, size_t *off, const char *icon, bool charging, long cap)
{
	if (*off >= sz)
		return;
	const char *sep = (*off > 0) ? " " : "";
	const char *chg = charging ? "\xf3\xb0\x82\x84" : ""; /* 󰂄 */
	int n = snprintf(out + *off, sz - *off, "%s%s%s %ld%%", sep, icon, chg, cap);
	if (n > 0) {
		if ((size_t)n >= sz - *off)
			*off = sz - 1;
		else
			*off += (size_t)n;
	}
}

static void
read_periph_bat(char *out, size_t sz)
{
	out[0] = '\0';
	size_t off = 0;
	time_t now = time(NULL);

	/* Source 1: kernel power_supply with scope=Device (Bluetooth GATT, HID++, etc.) */
	DIR *dir = opendir("/sys/class/power_supply");
	if (dir) {
		struct dirent *de;
		while ((de = readdir(dir)) != NULL) {
			if (de->d_name[0] == '.')
				continue;
			char path[320], scope[32], cap_s[32], status[32], model[128];
			snprintf(path, sizeof(path), "/sys/class/power_supply/%s/scope", de->d_name);
			if (!read_line(path, scope, sizeof(scope)) || strcmp(scope, "Device") != 0)
				continue;

			snprintf(path, sizeof(path), "/sys/class/power_supply/%s/capacity", de->d_name);
			long cap = 0;
			if (!read_line(path, cap_s, sizeof(cap_s)) || !parse_nonneg_long(cap_s, &cap))
				continue;

			snprintf(path, sizeof(path), "/sys/class/power_supply/%s/status", de->d_name);
			if (!read_line(path, status, sizeof(status)))
				status[0] = '\0';

			snprintf(path, sizeof(path), "/sys/class/power_supply/%s/model_name", de->d_name);
			if (!read_line(path, model, sizeof(model)))
				model[0] = '\0';

			append_entry(out, sz, &off, periph_icon(model, de->d_name),
			             strcmp(status, "Charging") == 0, cap);
		}
		closedir(dir);
	}

	/* Source 2: hidraw bridge state files ($XDG_RUNTIME_DIR/peripheral-battery) */
	char state_dir[256];
	const char *xdg = getenv("XDG_RUNTIME_DIR");
	if (xdg && *xdg)
		snprintf(state_dir, sizeof(state_dir), "%s/peripheral-battery", xdg);
	else
		snprintf(state_dir, sizeof(state_dir), "/tmp/peripheral-battery-%lu/peripheral-battery",
		         (unsigned long)getuid());

	dir = opendir(state_dir);
	if (dir) {
		struct dirent *de;
		while ((de = readdir(dir)) != NULL) {
			size_t len = strlen(de->d_name);
			if (len < 7 || strcmp(de->d_name + len - 6, ".state") != 0)
				continue;
			char path[512];
			snprintf(path, sizeof(path), "%s/%s", state_dir, de->d_name);
			FILE *fp = fopen(path, "r");
			if (!fp)
				continue;

			char kind[64] = "device", status[32] = "";
			long cap = -1, updated = -1;
			char line[256];
			while (fgets(line, sizeof(line), fp)) {
				size_t ln = strlen(line);
				while (ln > 0 && (line[ln - 1] == '\n' || line[ln - 1] == '\r'))
					line[--ln] = '\0';
				char *eq = strchr(line, '=');
				if (!eq)
					continue;
				*eq = '\0';
				const char *k = line, *v = eq + 1;
				if (strcmp(k, "kind") == 0)
					snprintf(kind, sizeof(kind), "%s", v);
				else if (strcmp(k, "status") == 0)
					snprintf(status, sizeof(status), "%s", v);
				else if (strcmp(k, "capacity") == 0)
					parse_nonneg_long(v, &cap);
				else if (strcmp(k, "updated") == 0)
					parse_nonneg_long(v, &updated);
			}
			fclose(fp);

			if (cap < 0 || updated < 0 || (now - (time_t)updated) > PERIPH_MAX_AGE_SEC)
				continue;
			append_entry(out, sz, &off, periph_icon(kind, NULL),
			             strcmp(status, "Charging") == 0, cap);
		}
		closedir(dir);
	}
}

/* ---------- Main loop ---------- */

static void
sleep_to_next_second(void)
{
	struct timespec now, req;
	clock_gettime(CLOCK_REALTIME, &now);
	req.tv_sec = 0;
	req.tv_nsec = 1000000000L - now.tv_nsec;
	if (req.tv_nsec <= 0 || req.tv_nsec > 1000000000L)
		req.tv_nsec = 1000000000L;
	nanosleep(&req, NULL);
}

int
main(int argc, char **argv)
{
	bool to_stdout = false;
	bool once = false;

	for (int i = 1; i < argc; i++) {
		if (strcmp(argv[i], "-o") == 0) {
			to_stdout = true;
		} else if (strcmp(argv[i], "-1") == 0) {
			to_stdout = true;
			once = true;
		} else {
			fprintf(stderr, "usage: status [-o] [-1]\n");
			return 1;
		}
	}

	signal(SIGPIPE, SIG_IGN);

	struct sigaction sa;
	memset(&sa, 0, sizeof(sa));
	sigemptyset(&sa.sa_mask);
	sa.sa_handler = on_term;
	sigaction(SIGINT, &sa, NULL);
	sigaction(SIGTERM, &sa, NULL);
	sa.sa_handler = on_usr1;
	sigaction(SIGUSR1, &sa, NULL);

	Display *dpy = NULL;
	if (!to_stdout) {
		dpy = XOpenDisplay(NULL);
		if (!dpy) {
			fprintf(stderr, "status: cannot open display\n");
			return 1;
		}
	}

	struct net_state net_st;
	memset(&net_st, 0, sizeof(net_st));

	char net_s[32] = "";
	char vol_s[32] = "";
	char mem_s[32] = "";
	char periph_s[128] = "";
	char bat_s[32] = "";
	char date_s[64] = "";
	char status[512] = "";
	char prev[512] = "";

	unsigned long tick = 0;
	bool force_vol = true;
	bool force_periph = true;
	bool force_net = true;

	while (running) {
		if (woken) {
			woken = 0;
			force_vol = true;
			force_periph = true;
		}

		if (tick % 3 == 0 || force_net) {
			read_net(&net_st, force_net, net_s, sizeof(net_s));
			force_net = false;
		}
		if (tick % 10 == 0 || force_vol) {
			read_vol(vol_s, sizeof(vol_s));
			force_vol = false;
		}
		if (tick % 2 == 0)
			read_mem(mem_s, sizeof(mem_s));
		if (tick % 5 == 0)
			read_bat(bat_s, sizeof(bat_s));
		if (tick % 5 == 0 || force_periph) {
			read_periph_bat(periph_s, sizeof(periph_s));
			force_periph = false;
		}

		time_t now = time(NULL);
		struct tm tm;
		localtime_r(&now, &tm);
		strftime(date_s, sizeof(date_s), "\xf3\xb0\x83\xb0 %Y-%m-%d %H:%M:%S", &tm);

		const char *parts[] = { net_s, vol_s, mem_s, periph_s, bat_s, date_s };
		size_t off = 0;
		status[0] = '\0';

		for (size_t i = 0; i < sizeof(parts) / sizeof(parts[0]); i++) {
			if (!parts[i][0] || off + 1 >= sizeof(status))
				continue;
			int n = snprintf(status + off, sizeof(status) - off, "%s%s",
			                 off ? " \xe2\x94\x82 " : " ", parts[i]);
			if (n > 0)
				off += ((size_t)n < sizeof(status) - off) ? (size_t)n : sizeof(status) - 1 - off;
		}
		if (off + 1 < sizeof(status)) {
			status[off++] = ' ';
			status[off] = '\0';
		}

		if (strcmp(status, prev) != 0) {
			if (to_stdout) {
				puts(status);
				fflush(stdout);
			} else {
				XStoreName(dpy, DefaultRootWindow(dpy), status);
				XFlush(dpy);
			}
			snprintf(prev, sizeof(prev), "%s", status);
		}

		if (once)
			break;

		tick++;
		if (!woken && running)
			sleep_to_next_second();
	}

	if (dpy)
		XCloseDisplay(dpy);
	return 0;
}
