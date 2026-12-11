PREFIX ?= /usr/local
CC     ?= cc
CFLAGS ?= -std=c99 -O2 -Wall -Wextra -Werror -pedantic
LDLIBS ?= -lX11 -lXext -lXss -lXi

all: dpms-mouse-guard

dpms-mouse-guard: dpms-mouse-guard.c
	$(CC) $(CFLAGS) $(CPPFLAGS) -o $@ $< $(LDFLAGS) $(LDLIBS)

install: dpms-mouse-guard
	install -Dm755 dpms-mouse-guard "$(DESTDIR)$(PREFIX)/bin/dpms-mouse-guard"

clean:
	rm -f dpms-mouse-guard

.PHONY: all install clean
