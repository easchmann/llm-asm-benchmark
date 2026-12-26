# void popcount(long n, const unsigned long *a, long *counts)
#
# counts_i = popcount(a_i) for 0 <= i < n
#
# System V AMD64: rdi = n, rsi = a, rdx = counts
# Uses AVX2 for the 4-element body and scalar SWAR for the tail (< 4 elements).
# Uses only SSE2/AVX/AVX2 instructions; no POPCNT, no calls, no callee-saved regs.

	.text
	.globl popcount
	.type popcount, @function
popcount:
	# rcx = n (remaining element count)
	movq	%rdi, %rcx
	# Nothing else needs saving: only caller-saved registers are used.

	# ---------------------------------------------------------------
	# Vector loop: 4 qwords (32 bytes) per iteration, while rcx >= 4
	# ---------------------------------------------------------------
	cmpq	$4, %rcx
	jb	.Ltail_setup

	vmovdqa	.popcnt_table(%rip), %ymm4	# byte popcount table (0..15, twice)
	vmovdqa	.nibble_mask(%rip), %ymm5	# 0x0F in every byte
	vpxor	%ymm6, %ymm6, %ymm6		# zero for vpsadbw

.Lvec:
	vmovdqu	(%rsi), %ymm0			# x: 4 qwords

	# lo nibbles
	vpand	%ymm5, %ymm0, %ymm1		# lo = x & 0x0F

	# hi nibbles: wordwise >>4 then mask
	vpsrlw	$4, %ymm0, %ymm2
	vpand	%ymm5, %ymm2, %ymm2		# hi = (x >> 4) & 0x0F (per byte)

	# table lookup on each nibble.
	# AT&T: vpshufb index, table, dest  (Intel: vpshufb dest, table, index)
	vpshufb	%ymm1, %ymm4, %ymm1		# p1 = table[lo]
	vpshufb	%ymm2, %ymm4, %ymm2		# p2 = table[hi]

	vpaddb	%ymm2, %ymm1, %ymm1		# p = popcount per byte

	# horizontal byte sums per 64-bit lane -> the four popcounts
	vpsadbw	%ymm6, %ymm1, %ymm0

	vmovdqu	%ymm0, (%rdx)

	addq	$32, %rsi
	addq	$32, %rdx
	subq	$4, %rcx
	cmpq	$4, %rcx
	jae	.Lvec

.Ltail_setup:
	# ---------------------------------------------------------------
	# Scalar tail loop: SWAR popcount, one qword per iteration
	# rax = value, rdi = scratch, r8-r11 = constants
	# ---------------------------------------------------------------
	movabsq	$0x5555555555555555, %r8
	movabsq	$0x3333333333333333, %r9
	movabsq	$0x0F0F0F0F0F0F0F0F, %r10
	movabsq	$0x0101010101010101, %r11

	testq	%rcx, %rcx
	jz	.Ldone

.Ltail:
	movq	(%rsi), %rax

	# pairs: rax -= (rax >> 1) & 0x5555...
	movq	%rax, %rdi
	shrq	$1, %rdi
	andq	%r8, %rdi
	subq	%rdi, %rax

	# nibbles: rax = (rax & 0x3333...) + ((rax >> 2) & 0x3333...)
	movq	%rax, %rdi
	shrq	$2, %rdi
	andq	%r9, %rax
	andq	%r9, %rdi
	addq	%rdi, %rax

	# bytes: sum adjacent 4-bit fields, keep low nibble of each byte
	movq	%rax, %rdi
	shrq	$4, %rdi
	addq	%rdi, %rax
	andq	%r10, %rax

	# total per 64-bit lane: multiply accumulates byte sums into the top byte
	imulq	%r11, %rax
	shrq	$56, %rax

	movq	%rax, (%rdx)

	addq	$8, %rsi
	addq	$8, %rdx
	decq	%rcx
	jnz	.Ltail

.Ldone:
	vzeroupper
	ret

	.size	popcount, .-popcount

	.section	.rodata
	.align	32
.popcnt_table:
	.byte	0, 1, 1, 2, 1, 2, 2, 3, 1, 2, 2, 3, 2, 3, 3, 4
	.byte	0, 1, 1, 2, 1, 2, 2, 3, 1, 2, 2, 3, 2, 3, 3, 4
	.align	32
.nibble_mask:
	.byte	0x0F, 0x0F, 0x0F, 0x0F, 0x0F, 0x0F, 0x0F, 0x0F
	.byte	0x0F, 0x0F, 0x0F, 0x0F, 0x0F, 0x0F, 0x0F, 0x0F
	.byte	0x0F, 0x0F, 0x0F, 0x0F, 0x0F, 0x0F, 0x0F, 0x0F
	.byte	0x0F, 0x0F, 0x0F, 0x0F, 0x0F, 0x0F, 0x0F, 0x0F
