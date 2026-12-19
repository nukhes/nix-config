/* X11 daemon to disable slave pointers while DPMS is active */
#define _POSIX_C_SOURCE 200809L

#include <errno.h>
#include <poll.h>
#include <signal.h>
#include <stdbool.h>
#include <stdio.h>
#include <string.h>
#include <unistd.h>

#include <X11/Xatom.h>
#include <X11/Xlib.h>
#include <X11/extensions/XInput2.h>
#include <X11/extensions/dpms.h>

#define MAX_DISABLED 64

static volatile sig_atomic_t running = 1;

static void
stop(int s)
{
	(void)s;
	running = 0;
}

static int
ignore_xerror(Display *dpy, XErrorEvent *ev)
{
	(void)dpy;
	(void)ev;
	return 0;
}

static void
run_wake_cmd(const char *cmd)
{
	if (!cmd || !*cmd)
		return;
	pid_t pid = fork();
	if (pid == 0) {
		signal(SIGCHLD, SIG_DFL);
		signal(SIGINT, SIG_DFL);
		signal(SIGTERM, SIG_DFL);
		execl(cmd, cmd, (char *)NULL);
		_exit(127);
	}
}

static bool
id_tracked(const int *ids, size_t n, int id)
{
	for (size_t i = 0; i < n; i++)
		if (ids[i] == id)
			return true;
	return false;
}

static void
disable_pointers(Display *dpy, Atom prop, int *disabled, size_t *n_disabled)
{
	int n = 0;
	XIDeviceInfo *info = XIQueryDevice(dpy, XIAllDevices, &n);
	if (!info)
		return;

	bool changed = false;
	unsigned char off = 0;

	for (int i = 0; i < n; i++) {
		if (info[i].use != XISlavePointer || !info[i].enabled || !info[i].name)
			continue;
		if (strstr(info[i].name, "XTEST") || strstr(info[i].name, "Virtual core"))
			continue;
		XIChangeProperty(dpy, info[i].deviceid, prop, XA_INTEGER, 8,
		                 XIPropModeReplace, &off, 1);
		if (*n_disabled < MAX_DISABLED && !id_tracked(disabled, *n_disabled, info[i].deviceid))
			disabled[(*n_disabled)++] = info[i].deviceid;
		changed = true;
	}
	XIFreeDeviceInfo(info);

	if (changed)
		XFlush(dpy);
}

static void
restore_pointers(Display *dpy, Atom prop, int *disabled, size_t *n_disabled)
{
	if (*n_disabled == 0)
		return;

	int n = 0;
	XIDeviceInfo *info = XIQueryDevice(dpy, XIAllDevices, &n);
	if (info) {
		bool changed = false;
		unsigned char on = 1;
		for (int i = 0; i < n; i++) {
			if (!id_tracked(disabled, *n_disabled, info[i].deviceid))
				continue;
			if (!info[i].enabled &&
			    (info[i].use == XISlavePointer || info[i].use == XIFloatingSlave)) {
				XIChangeProperty(dpy, info[i].deviceid, prop, XA_INTEGER, 8,
				                 XIPropModeReplace, &on, 1);
				changed = true;
			}
		}
		XIFreeDeviceInfo(info);
		if (changed)
			XFlush(dpy);
	}
	*n_disabled = 0;
}

int
main(int argc, char **argv)
{
	const char *wake_cmd = argc > 1 ? argv[1] : NULL;

	struct sigaction sa;
	memset(&sa, 0, sizeof(sa));
	sigemptyset(&sa.sa_mask);
	sa.sa_handler = stop;
	sigaction(SIGINT, &sa, NULL);
	sigaction(SIGTERM, &sa, NULL);

	struct sigaction sa_chld;
	memset(&sa_chld, 0, sizeof(sa_chld));
	sigemptyset(&sa_chld.sa_mask);
	sa_chld.sa_handler = SIG_IGN;
	sa_chld.sa_flags = SA_NOCLDWAIT;
	sigaction(SIGCHLD, &sa_chld, NULL);

	XSetErrorHandler(ignore_xerror);

	Display *dpy = XOpenDisplay(NULL);
	if (!dpy) {
		fprintf(stderr, "dpms-mouse-guard: cannot open display\n");
		return 1;
	}

	int ev, err, op;
	int xi_major = 2, xi_minor = 0;
	if (!DPMSQueryExtension(dpy, &ev, &err) ||
	    !XQueryExtension(dpy, "XInputExtension", &op, &ev, &err) ||
	    XIQueryVersion(dpy, &xi_major, &xi_minor) != Success) {
		fprintf(stderr, "dpms-mouse-guard: missing DPMS or XInput2\n");
		XCloseDisplay(dpy);
		return 1;
	}

	Window root = DefaultRootWindow(dpy);
	Atom prop = XInternAtom(dpy, "Device Enabled", False);
	if (prop == None) {
		fprintf(stderr, "dpms-mouse-guard: missing Device Enabled atom\n");
		XCloseDisplay(dpy);
		return 1;
	}

	unsigned char mask[XIMaskLen(XI_HierarchyChanged)] = {0};
	XISetMask(mask, XI_HierarchyChanged);
	XIEventMask em = { .deviceid = XIAllDevices, .mask_len = sizeof(mask), .mask = mask };
	XISelectEvents(dpy, root, &em, 1);

	struct pollfd pfd = { .fd = ConnectionNumber(dpy), .events = POLLIN };
	int disabled[MAX_DISABLED];
	size_t n_disabled = 0;
	bool was_asleep = false;
	bool hierarchy_changed = true;

	while (running) {
		CARD16 lvl = DPMSModeOn;
		BOOL st = False;
		bool asleep = DPMSInfo(dpy, &lvl, &st) && st && lvl != DPMSModeOn;

		if (asleep) {
			if (!was_asleep || hierarchy_changed)
				disable_pointers(dpy, prop, disabled, &n_disabled);
		} else if (was_asleep) {
			restore_pointers(dpy, prop, disabled, &n_disabled);
			run_wake_cmd(wake_cmd);
		}
		was_asleep = asleep;
		hierarchy_changed = false;

		while (XPending(dpy) > 0) {
			XEvent xev;
			XNextEvent(dpy, &xev);
			if (xev.type == GenericEvent) {
				if (XGetEventData(dpy, &xev.xcookie)) {
					if (xev.xcookie.extension == op &&
					    xev.xcookie.evtype == XI_HierarchyChanged)
						hierarchy_changed = true;
					XFreeEventData(dpy, &xev.xcookie);
				}
			}
		}
		if (poll(&pfd, 1, 1000) < 0 && errno != EINTR)
			break;
	}

	restore_pointers(dpy, prop, disabled, &n_disabled);
	XCloseDisplay(dpy);
	return 0;
}
