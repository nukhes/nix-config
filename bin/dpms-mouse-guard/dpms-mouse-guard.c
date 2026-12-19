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
		execl(cmd, cmd, (char *)NULL);
		_exit(127);
	}
}

static void
sync_pointers(Display *dpy, Atom prop, bool enable)
{
	int n = 0;
	XIDeviceInfo *info = XIQueryDevice(dpy, XIAllDevices, &n);
	if (!info)
		return;

	bool changed = false;
	unsigned char val = enable ? 1 : 0;

	for (int i = 0; i < n; i++) {
		if ((info[i].use != XISlavePointer && info[i].use != XIFloatingSlave) || !info[i].name)
			continue;
		if (strstr(info[i].name, "XTEST") || strstr(info[i].name, "Virtual core"))
			continue;
		if ((bool)info[i].enabled != enable) {
			XIChangeProperty(dpy, info[i].deviceid, prop, XA_INTEGER, 8,
			                 XIPropModeReplace, &val, 1);
			changed = true;
		}
	}
	XIFreeDeviceInfo(info);

	if (changed)
		XFlush(dpy);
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
	if (!DPMSQueryExtension(dpy, &ev, &err) ||
	    !XQueryExtension(dpy, "XInputExtension", &op, &ev, &err)) {
		fprintf(stderr, "dpms-mouse-guard: missing DPMS or XInput2\n");
		XCloseDisplay(dpy);
		return 1;
	}

	Window root = DefaultRootWindow(dpy);
	Atom prop = XInternAtom(dpy, "Device Enabled", False);

	unsigned char mask[XIMaskLen(XI_HierarchyChanged)] = {0};
	XISetMask(mask, XI_HierarchyChanged);
	XIEventMask em = { .deviceid = XIAllDevices, .mask_len = sizeof(mask), .mask = mask };
	XISelectEvents(dpy, root, &em, 1);

	struct pollfd pfd = { .fd = ConnectionNumber(dpy), .events = POLLIN };
	bool was_asleep = false;

	while (running) {
		CARD16 lvl = DPMSModeOn;
		BOOL st = False;
		bool asleep = DPMSInfo(dpy, &lvl, &st) && st && lvl != DPMSModeOn;
		sync_pointers(dpy, prop, !asleep);
		if (was_asleep && !asleep)
			run_wake_cmd(wake_cmd);
		was_asleep = asleep;

		while (XPending(dpy) > 0) {
			XEvent xev;
			XNextEvent(dpy, &xev);
		}
		if (poll(&pfd, 1, 1000) < 0 && errno != EINTR)
			break;
	}

	sync_pointers(dpy, prop, true);
	XCloseDisplay(dpy);
	return 0;
}
