# sort8(long n, long *a)
# Sorts each block of 8 consecutive longs in place with a scalar
# insertion sort. GNU assembler, AT&T syntax, System V x86-64 Linux.

	.text
	.globl	sort8
	.type	sort8, @function
sort8:
	# rdi = n, rsi = a
	movq	%rdi, %rax
	shrq	$3, %rax			# number of groups (n is a positive multiple of 8)
	testq	%rax, %rax
	je	.Ldone
	movq	%rax, %rdi			# rdi = group counter

.Lgroup:
	# insertion sort of the 8 longs at (%rsi) ... 56(%rsi)
	movl	$1, %ecx			# i = 1
.Li_loop:
	movq	(%rsi,%rcx,8), %rax		# key = a[i]
	leaq	-1(%rcx), %rdx			# j = i - 1
.Lj_loop:
	testq	%rdx, %rdx
	js	.Linsert			# j < 0 -> insert at position 0
	movq	(%rsi,%rdx,8), %r8		# r8 = a[j]
	cmpq	%rax, %r8			# compare a[j] with key (signed)
	jle	.Linsert			# a[j] <= key -> stop shifting
	movq	%r8, 8(%rsi,%rdx,8)		# a[j+1] = a[j]
	decq	%rdx
	jmp	.Lj_loop
.Linsert:
	movq	%rax, 8(%rsi,%rdx,8)		# a[j+1] = key
	incq	%rcx
	cmpq	$7, %rcx
	jle	.Li_loop

	addq	$64, %rsi			# advance to the next group of 8 longs
	decq	%rdi
	jnz	.Lgroup

.Ldone:
	ret
	.size	sort8, .-sort8
