	# void popcount(long n, const unsigned long *a, long *counts)
	#
	# System V AMD64:  n = %rdi, a = %rsi, counts = %rdx
	#
	# 4 elements (32 bytes) per iteration with AVX2: nibble popcount table
	# (vpshufb) + vpsadbw horizontal sum.  Up to 3 remaining elements are
	# finished with one 128-bit step (2 elements) and, if one is left, one
	# scalar SWAR popcount.  Leaf function: no stack frame, no pushes.
	#
	# NOTE: vpshufb operands in AT&T syntax are (control, data, dest), i.e.
	#       vpshufb %idx, %table, %dst  ==  Intel  vpshufb dst, table, idx
	#       so the table must be the *data* operand and the nibble values
	#       the *control* operand.

	.text
	.globl	popcount
	.type	popcount, @function
	.p2align 4
popcount:
	.cfi_startproc

	# rcx = floor(n/4)  = number of 32-byte vector iterations
	# rdi = n & 3       = number of leftover elements (0..3)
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
	vpshufb	%ymm1, %ymm4, %ymm7	# table[nibble] -> low-nibble popcounts  (0..4)
	vpshufb	%ymm2, %ymm4, %ymm3	# table[nibble] -> high-nibble popcounts (0..4)
	vpaddb	%ymm3, %ymm7, %ymm3	# byte popcounts (0..8, never overflows)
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
	vpshufb	%xmm1, %xmm4, %xmm7	# table[nibble] -> low-nibble popcounts
	vpshufb	%xmm2, %xmm4, %xmm3	# table[nibble] -> high-nibble popcounts
	vpaddb	%xmm3, %xmm7, %xmm3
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
