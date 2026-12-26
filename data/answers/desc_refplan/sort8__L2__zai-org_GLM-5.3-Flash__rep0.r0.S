# sort8(long n, long *a)
# Sorts each aligned block of 8 consecutive longs in place with a
# scalar insertion sort. AT&T syntax, GAS, System V x86-64 Linux.

	.text
	.globl	sort8
	.type	sort8, @function
sort8:
	# rdi = n, rsi = a
	mov			rax, rdi
	shr			rax, 3			# number of groups (n positive multiple of 8)
	test		rax, rax
	jz			.Ldone
	mov			rdi, rax		# rdi = group counter (caller-saved, no need to preserve)

.Lgroup:
	# insertion sort of the 8 longs at [rsi .. rsi+56]
	mov			ecx, 1			# i = 1
.Li_loop:
	mov			rax, [rsi + rcx*8]		# key = a[i]
	lea			rdx, [rcx - 1]			# j = i - 1
.Lj_loop:
	test		rdx, rdx
	js			.Linsert				# j < 0 -> insert at position 0
	mov			r8, [rsi + rdx*8]		# r8 = a[j]
	cmp			r8, rax
	jle			.Linsert				# a[j] <= key (signed) -> stop shifting
	mov			[rsi + rdx*8 + 8], r8	# a[j+1] = a[j]
	dec			rdx
	jmp			.Lj_loop
.Linsert:
	mov			[rsi + rdx*8 + 8], rax	# a[j+1] = key
	inc			rcx
	cmp			rcx, 7
	jle			.Li_loop

	add			rsi, 64					# next group of 8 longs
	dec			rdi
	jnz			.Lgroup

.Ldone:
	ret
	.size	sort8, .-sort8
