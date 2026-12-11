PREFIX ?= /usr/local
CC     ?= cc
CFLAGS ?= -std=c99 -O2 -Wall -Wextra -Werror -pedantic
LDLIBS ?= -lX11

all: dwm-status

dwm-status: dwm-status.c
	$(CC) $(CFLAGS) $(CPPFLAGS) -o $@ $< $(LDFLAGS) $(LDLIBS)

install: dwm-status
	install -Dm755 dwm-status "$(DESTDIR)$(PREFIX)/bin/dwm-status"

clean:
	rm -f dwm-status

.PHONY: all install clean
