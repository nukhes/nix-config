/* Minimal X11 daemon: disable slave pointers while DPMS/ScreenSaver is active. */
#define _POSIX_C_SOURCE 200809L

#include <errno.h>
#include <poll.h>
#include <signal.h>
#include <stdbool.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>

#include <X11/Xatom.h>
#include <X11/Xlib.h>
#include <X11/extensions/XInput2.h>
#include <X11/extensions/dpms.h>
#include <X11/extensions/scrnsaver.h>

#define MAX_DEVS 64

struct saved_dev {
	int id;
	char name[128];
};

static volatile sig_atomic_t running = 1;

static void
on_signal(int sig)
{
	(void)sig;
	running = 0;
}

static int
x11_error_handler(Display *dpy, XErrorEvent *ev)
{
	(void)dpy;
	(void)ev;
	return 0;
}

static void
state_file_path(char *buf, size_t sz)
{
	const char *xdg = getenv("XDG_RUNTIME_DIR");
	if (xdg && *xdg)
		snprintf(buf, sz, "%s/dpms-mouse-guard.state", xdg);
	else
		snprintf(buf, sz, "/tmp/dpms-mouse-guard-%lu.state", (unsigned long)getuid());
}

static void
save_state(const char *path, const struct saved_dev *devs, size_t count)
{
	if (count == 0) {
		unlink(path);
		return;
	}
	char tmp[300];
	snprintf(tmp, sizeof(tmp), "%s.tmp.%ld", path, (long)getpid());
	FILE *fp = fopen(tmp, "w");
	if (!fp)
		return;
	for (size_t i = 0; i < count; i++)
		fprintf(fp, "%d\t%s\n", devs[i].id, devs[i].name);
	fclose(fp);
	rename(tmp, path);
}

static size_t
load_state(const char *path, struct saved_dev *devs, size_t max_devs)
{
	FILE *fp = fopen(path, "r");
	if (!fp)
		return 0;
	size_t count = 0;
	char line[256];
	while (count < max_devs && fgets(line, sizeof(line), fp)) {
		char *tab = strchr(line, '\t');
		if (!tab)
			continue;
		*tab = '\0';
		char *name = tab + 1;
		size_t n = strlen(name);
		while (n > 0 && (name[n - 1] == '\n' || name[n - 1] == '\r'))
			name[--n] = '\0';
		devs[count].id = atoi(line);
		snprintf(devs[count].name, sizeof(devs[count].name), "%s", name);
		count++;
	}
	fclose(fp);
	return count;
}

static void
set_dev_enabled(Display *dpy, Atom prop, int dev_id, bool enabled)
{
	unsigned char val = enabled ? 1 : 0;
	XIChangeProperty(dpy, dev_id, prop, XA_INTEGER, 8, XIPropModeReplace, &val, 1);
}

static bool
is_ignored_pointer(const char *name)
{
	return strstr(name, "XTEST") != NULL || strstr(name, "Virtual core") != NULL;
}

static void
disable_pointers(Display *dpy, Atom prop, struct saved_dev *devs, size_t *count, const char *state_path)
{
	int ndevs = 0;
	XIDeviceInfo *info = XIQueryDevice(dpy, XIAllDevices, &ndevs);
	if (!info)
		return;

	bool changed = false;
	for (int i = 0; i < ndevs && *count < MAX_DEVS; i++) {
		if (info[i].use != XISlavePointer || !info[i].enabled)
			continue;
		if (!info[i].name || is_ignored_pointer(info[i].name))
			continue;
		bool already = false;
		for (size_t j = 0; j < *count; j++) {
			if (devs[j].id == info[i].deviceid) {
				already = true;
				break;
			}
		}
		if (already)
			continue;
		set_dev_enabled(dpy, prop, info[i].deviceid, false);
		devs[*count].id = info[i].deviceid;
		snprintf(devs[*count].name, sizeof(devs[*count].name), "%s", info[i].name);
		(*count)++;
		changed = true;
	}
	XIFreeDeviceInfo(info);

	if (changed) {
		XSync(dpy, False);
		save_state(state_path, devs, *count);
	}
}

static void
restore_pointers(Display *dpy, Atom prop, struct saved_dev *devs, size_t *count, const char *state_path)
{
	if (*count == 0)
		return;

	int ndevs = 0;
	XIDeviceInfo *info = XIQueryDevice(dpy, XIAllDevices, &ndevs);
	if (info) {
		for (size_t i = 0; i < *count; i++) {
			for (int j = 0; j < ndevs; j++) {
				if (info[j].deviceid != devs[i].id)
					continue;
				if (!info[j].enabled && info[j].name &&
				    strcmp(info[j].name, devs[i].name) == 0 &&
				    (info[j].use == XISlavePointer || info[j].use == XIFloatingSlave)) {
					set_dev_enabled(dpy, prop, info[j].deviceid, true);
				}
				break;
			}
		}
		XIFreeDeviceInfo(info);
		XSync(dpy, False);
	}

	*count = 0;
	save_state(state_path, devs, 0);
}

static bool
is_display_asleep(Display *dpy, Window root, bool has_dpms, bool has_xss, XScreenSaverInfo *ss)
{
	if (has_dpms) {
		CARD16 level = DPMSModeOn;
		BOOL state = False;
		if (DPMSInfo(dpy, &level, &state) && state && level != DPMSModeOn)
			return true;
	}
	if (has_xss && ss) {
		if (XScreenSaverQueryInfo(dpy, root, ss) && ss->state == ScreenSaverOn)
			return true;
	}
	return false;
}

int
main(void)
{
	struct sigaction sa;
	memset(&sa, 0, sizeof(sa));
	sigemptyset(&sa.sa_mask);
	sa.sa_handler = on_signal;
	sigaction(SIGINT, &sa, NULL);
	sigaction(SIGTERM, &sa, NULL);

	XSetErrorHandler(x11_error_handler);

	Display *dpy = XOpenDisplay(NULL);
	if (!dpy) {
		fprintf(stderr, "dpms-mouse-guard: cannot open X11 display\n");
		return 1;
	}

	Window root = DefaultRootWindow(dpy);
	Atom prop = XInternAtom(dpy, "Device Enabled", False);

	int ev_base = 0, err_base = 0;
	bool has_dpms = DPMSQueryExtension(dpy, &ev_base, &err_base) != 0;
	bool has_xss = XScreenSaverQueryExtension(dpy, &ev_base, &err_base) != 0;
	XScreenSaverInfo *ss = has_xss ? XScreenSaverAllocInfo() : NULL;
	if (has_xss)
		XScreenSaverSelectInput(dpy, root, ScreenSaverNotifyMask);

	char state_path[256];
	state_file_path(state_path, sizeof(state_path));

	struct saved_dev devs[MAX_DEVS];
	size_t count = load_state(state_path, devs, MAX_DEVS);

	struct pollfd pfd;
	pfd.fd = ConnectionNumber(dpy);
	pfd.events = POLLIN;

	while (running) {
		if (is_display_asleep(dpy, root, has_dpms, has_xss, ss))
			disable_pointers(dpy, prop, devs, &count, state_path);
		else if (count > 0)
			restore_pointers(dpy, prop, devs, &count, state_path);

		while (XPending(dpy) > 0) {
			XEvent ev;
			XNextEvent(dpy, &ev);
		}

		/* Event-driven for ScreenSaverNotify; 1s fallback catches manual `xset dpms force off`. */
		int rc = poll(&pfd, 1, 1000);
		if (rc < 0 && errno != EINTR)
			break;
	}

	restore_pointers(dpy, prop, devs, &count, state_path);
	if (ss)
		XFree(ss);
	XCloseDisplay(dpy);
	return 0;
}
