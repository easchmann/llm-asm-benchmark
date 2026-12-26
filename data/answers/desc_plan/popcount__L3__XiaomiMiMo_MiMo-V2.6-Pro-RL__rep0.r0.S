	# void popcount(long n, const unsigned long *a, long *counts)
	#
	# System V AMD64:  n = %rdi, a = %rsi, counts = %rdx
	#
	# Strategy: 4 elements per iteration with AVX2 (nibble table + vpsadbw),
	# tail handled with one 128-bit step (up to 2 elements) and, if one element
	# is left, a scalar SWAR popcount.  Leaf function: no stack frame, no pushes.
	# Everything is computed exactly within bounds: no over-reads / over-stores.

	.text
	.globl	popcount
	.type	popcount, @function
	.p2align 4
popcount:
	.cfi_startproc

	# rcx = floor(n/4)  (vector iterations), edi = n & 3 (leftover elements)
	movq	%rdi, %rcx
	shrq	$2, %rcx
	andl	$3, %edi		# 32-bit op zeroes the upper half of %rdi

	# constants (loaded once)
	vbroadcasti128	.Ltbl(%rip), %ymm4	# 16-byte nibble popcount table, both lanes
	vpbroadcastb	.Lmask(%rip), %ymm5	# 0x0F in every byte
	vpxor		%ymm6, %ymm6, %ymm6	# zero (for vpsadbw)

	testq	%rcx, %rcx
	jz	.Ltail			# n < 4: skip the vector loop

	.p2align 4
.Lvec32:
	vmovdqu	(%rsi), %ymm0		# 4 unsigned long elements
	vpand	%ymm5, %ymm0, %ymm1	# low nibbles of every byte
	vpsrlw	$4, %ymm0, %ymm0	# shift within 16-bit lanes
	vpand	%ymm5, %ymm0, %ymm2	# high nibbles (mask drops the bits shifted in)
	vpshufb	%ymm4, %ymm1, %ymm1	# popcount of each low nibble  (0..4)
	vpshufb	%ymm4, %ymm2, %ymm2	# popcount of each high nibble (0..4)
	vpaddb	%ymm2, %ymm1, %ymm3	# popcount of each byte (0..8, never overflows)
	vpsadbw	%ymm6, %ymm3, %ymm0	# sum each 8 bytes -> popcount in each 64-bit lane
	vmovdqu	%ymm0, (%rdx)		# 4 long counts
	addq	$32, %rsi
	addq	$32, %rdx
	decq	%rcx
	jnz	.Lvec32

.Ltail:
	cmpq	$2, %rdi
	jb	.Lscalar		# 0 or 1 element left

	# two elements: 128-bit version of the same algorithm
	vmovdqu	(%rsi), %xmm0
	vpand	%xmm5, %xmm0, %xmm1
	vpsrlw	$4, %xmm0, %xmm0
	vpand	%xmm5, %xmm0, %xmm2
	vpshufb	%xmm4, %xmm1, %xmm1
	vpshufb	%xmm4, %xmm2, %xmm2
	vpaddb	%xmm2, %xmm1, %xmm3
	vpsadbw	%xmm6, %xmm3, %xmm0
	vmovdqu	%xmm0, (%rdx)		# 2 long counts
	addq	$16, %rsi
	addq	$16, %rdx
	subq	$2, %rdi		# now 0 or 1 left

.Lscalar:
	testq	%rdi, %rdi
	jz	.Ldone

	# last element: SWAR popcount (no popcnt dependency)
	movq	(%rsi), %rax
	movq	%rax, %r8
	shrq	$1, %r8
	movabs	$0x5555555555555555, %r9
	andq	%r9, %r8
	subq	%r8, %rax		# x -= (x >> 1) & 0x5555...
	movq	%rax, %r8
	shrq	$2, %r8
	movabs	$0x3333333333333333, %r9
	andq	%r9, %r8
	andq	%r9, %rax
	addq	%r8, %rax		# (x & 0x3333...) + ((x >> 2) & 0x3333...)
	movq	%rax, %r8
	shrq	$4, %r8
	addq	%r8, %rax
	movabs	$0x0F0F0F0F0F0F0F0F, %r8
	andq	%r8, %rax		# (x + (x >> 4)) & 0x0F0F...
	movabs	$0x0101010101010101, %r9
	imulq	%r9, %rax
	shrq	$56, %rax		# * 0x0101.. >> 56
	movq	%rax, (%rdx)

.Ldone:
	vzeroupper
	ret

	.cfi_endproc
	.size	popcount, .-popcount


	.section .rodata
	.align 16
.Ltbl:
	.byte	0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4	# popcount of nibble values 0..15
.Lmask:
	.byte	0x0F

	.section .note.GNU-stack,"",@progbits
