# -----------------------------------------------------------------------------
# popcount -- population count (number of set bits) for arrays of 64-bit words
#
#     void popcount(long n, const unsigned long *a, long *counts)
#
# System V AMD64 (Linux):
#   %rdi = n        number of elements (guaranteed to be at least 1)
#   %rsi = a        input array of n unsigned 64-bit integers
#   %rdx = counts   output array of n signed 64-bit integers, write-only
#
# For every i:  counts[i] = number of one bits in a[i]
#
# Vector fast path, eight elements per iteration (AVX2), classic SWAR:
#     x = x - ((x >> 1) & 5555...5)                       two-bit partial sums
#     x = (x & 3333...3) + ((x >> 2) & 3333...3)          four-bit partial sums
#     x = (x + (x >> 4)) & 0f0f...f                       byte-wise partial sums
# then VPSADBW adds the eight per-byte sums inside every 64-bit lane, leaving
# one complete bit count per input element.
#
# A scalar version of the very same SWAR formulas handles the remaining
# 0..3 elements.  No POPCNT instruction is required, nothing beyond
# SSE2/AVX/AVX2 is used, no AVX-512, no external calls and only
# caller-saved registers are touched.
# -----------------------------------------------------------------------------

	.text
	.globl	popcount
	.type	popcount, @function

	.p2align 4
popcount:
	mov	%rdi, %rax			# rax = elements still to process

	# broadcast the classic SWAR bit-count masks once
	vpbroadcastq	.Lm55(%rip), %ymm6
	vpbroadcastq	.Lm33(%rip), %ymm7
	vpbroadcastq	.Lm0f(%rip), %ymm8
	vpxor		%xmm9, %xmm9, %xmm9	# zero register for VPSADBW

	# ------------------ eight elements per iteration ------------------
.Lmain8:
	cmp	$8, %rax
	jb	.Lmain4

	vmovdqu	(%rsi), %ymm0			# a[i+0 .. i+3]
	vmovdqu	32(%rsi), %ymm3			# a[i+4 .. i+7]

	# --- block one: per-byte bit counts ---
	vpsrlq	$1, %ymm0, %ymm1
	vpand	%ymm6, %ymm1, %ymm1
	vpsubq	%ymm1, %ymm0, %ymm0		# two-bit partial sums
	vpand	%ymm7, %ymm0, %ymm1
	vpsrlq	$2, %ymm0, %ymm2
	vpand	%ymm7, %ymm2, %ymm2
	vpaddq	%ymm1, %ymm2, %ymm0		# four-bit partial sums
	vpsrlq	$4, %ymm0, %ymm1
	vpaddq	%ymm1, %ymm0, %ymm0
	vpand	%ymm8, %ymm0, %ymm0		# byte k = bits set in byte k

	# --- block one: add the eight byte counts of each 64-bit lane ---
	vextracti128	$1, %ymm0, %xmm1
	vpsadbw	%xmm9, %xmm0, %xmm0		# [count(i+0), count(i+1)]
	vpsadbw	%xmm9, %xmm1, %xmm1		# [count(i+2), count(i+3)]
	vmovdqu	%xmm0, (%rdx)
	vmovdqu	%xmm1, 16(%rdx)

	# --- block two: per-byte bit counts ---
	vpsrlq	$1, %ymm3, %ymm1
	vpand	%ymm6, %ymm1, %ymm1
	vpsubq	%ymm1, %ymm3, %ymm3
	vpand	%ymm7, %ymm3, %ymm1
	vpsrlq	$2, %ymm3, %ymm2
	vpand	%ymm7, %ymm2, %ymm2
	vpaddq	%ymm1, %ymm2, %ymm3
	vpsrlq	$4, %ymm3, %ymm1
	vpaddq	%ymm1, %ymm3, %ymm3
	vpand	%ymm8, %ymm3, %ymm3

	# --- block two: add the eight byte counts of each 64-bit lane ---
	vextracti128	$1, %ymm3, %xmm2
	vpsadbw	%xmm9, %xmm3, %xmm3		# [count(i+4), count(i+5)]
	vpsadbw	%xmm9, %xmm2, %xmm2		# [count(i+6), count(i+7)]
	vmovdqu	%xmm3, 32(%rdx)
	vmovdqu	%xmm2, 48(%rdx)

	add	$64, %rsi
	add	$64, %rdx
	sub	$8, %rax
	jmp	.Lmain8

	# ------------------ four elements per iteration ------------------
.Lmain4:
	cmp	$4, %rax
	jb	.Ltail_setup

	vmovdqu	(%rsi), %ymm0			# a[i+0 .. i+3]

	vpsrlq	$1, %ymm0, %ymm1
	vpand	%ymm6, %ymm1, %ymm1
	vpsubq	%ymm1, %ymm0, %ymm0		# two-bit partial sums
	vpand	%ymm7, %ymm0, %ymm1
	vpsrlq	$2, %ymm0, %ymm2
	vpand	%ymm7, %ymm2, %ymm2
	vpaddq	%ymm1, %ymm2, %ymm0		# four-bit partial sums
	vpsrlq	$4, %ymm0, %ymm1
	vpaddq	%ymm1, %ymm0, %ymm0
	vpand	%ymm8, %ymm0, %ymm0		# byte k = bits set in byte k

	vextracti128	$1, %ymm0, %xmm1
	vpsadbw	%xmm9, %xmm0, %xmm0		# [count(i+0), count(i+1)]
	vpsadbw	%xmm9, %xmm1, %xmm1		# [count(i+2), count(i+3)]
	vmovdqu	%xmm0, (%rdx)
	vmovdqu	%xmm1, 16(%rdx)

	add	$32, %rsi
	add	$32, %rdx
	sub	$4, %rax
	jmp	.Lmain4

	# ------------------ scalar tail (the last 0..3 elements) ------------------
.Ltail_setup:
	test	%rax, %rax
	je	.Ldone

	movabs	$0x5555555555555555, %r9	# two-bit mask
	movabs	$0x3333333333333333, %r10	# four-bit mask
	movabs	$0x0f0f0f0f0f0f0f0f, %r11	# byte mask
	movabs	$0x0101010101010101, %rcx	# byte-summation multiplier

.Ltail:
	mov	(%rsi), %r8			# x = a[i]
	mov	%r8, %rdi
	shr	$1, %rdi
	and	%r9, %rdi
	sub	%rdi, %r8			# two-bit partial sums
	mov	%r8, %rdi
	shr	$2, %rdi
	and	%r10, %rdi
	and	%r10, %r8
	add	%rdi, %r8			# four-bit partial sums
	mov	%r8, %rdi
	shr	$4, %rdi
	add	%rdi, %r8
	and	%r11, %r8			# byte-wise partial sums
	imul	%rcx, %r8			# horizontal sum of the bytes
	shr	$56, %r8			# total bits set of a[i]

	mov	%r8, (%rdx)			# counts[i] = result
	add	$8, %rsi
	add	$8, %rdx
	dec	%rax
	jne	.Ltail

.Ldone:
	vzeroupper
	ret

	.size	popcount, .-popcount

	# ------------------ vector SWAR constants ------------------
	.section	.rodata
	.p2align 3
.Lm55:	.quad	0x5555555555555555
.Lm33:	.quad	0x3333333333333333
.Lm0f:	.quad	0x0f0f0f0f0f0f0f0f

	.section	.note.GNU-stack,"",@progbits
