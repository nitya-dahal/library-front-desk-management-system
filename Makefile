all: library

library: library.o
	ld -m elf_i386 library.o -o library

library.o: library.asm
	nasm -f elf32 -g -F dwarf library.asm -o library.o

run: library
	./library

clean:
	rm -f library library.o

.PHONY: all run clean
