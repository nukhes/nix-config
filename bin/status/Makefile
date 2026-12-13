PREFIX ?= /usr/local
CC     ?= cc
CFLAGS ?= -std=c99 -O2 -Wall -Wextra -Werror -pedantic
LDLIBS ?= -lX11

all: status

status: status.c
	$(CC) $(CFLAGS) $(CPPFLAGS) -o $@ $< $(LDFLAGS) $(LDLIBS)

install: status
	install -Dm755 status "$(DESTDIR)$(PREFIX)/bin/status"

clean:
	rm -f status

.PHONY: all install clean
