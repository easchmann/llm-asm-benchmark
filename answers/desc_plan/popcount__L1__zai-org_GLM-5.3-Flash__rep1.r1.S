# void popcount(long n, const unsigned long *a, long *counts)
#
# System V AMD64: %rdi = n (>= 1), %rsi = a, %rdx = counts (output only).
# a and counts do not overlap; counts is write-only.
#
# Main path: AVX2, 4 qwords per iteration, SWAR popcount per 64-bit lane.
# Tail: scalar SWAR loop with the identical arithmetic.
# The POPCNT instruction is deliberately not used (SSE4.2/ABM is outside
# the allowed SSE2/AVX/AVX2 feature set).
# Leaf function: no calls, no stack frame, only caller-saved registers
# (%rax, %rcx, %rdx, %rsi, %rdi, %r8-%r11 and %ymm0-%ymm7).

	.text
	.globl	popcount
	.type	popcount, @function
popcount:
	# %rcx = n & 3 -> tail element count (0..3)
	movq	%rdi, %rcx
	andq	$3, %rcx
	# %rdi = n >> 2 -> number of 4-element groups
	shrq	$2, %rdi
	# %rsi = running pointer into a; %rdx = running pointer into counts.

	# load per-qword masks once
	vmovdqa	.Lmask55(%rip), %ymm1
	vmovdqa	.Lmask33(%rip), %ymm2
	vmovdqa	.Lmask0f(%rip), %ymm3
	vmovdqa	.Lmaskff(%rip), %ymm4

.Lmain:					# process 4 elements
	vmovdqu	(%rsi), %ymm0		# x = a[i..i+3]
	vpsrlq	$1, %ymm0, %ymm5
	vpand	%ymm1, %ymm5, %ymm5
	vpsubq	%ymm5, %ymm0, %ymm0	# x -= (x>>1) & 0x5555...
	vpsrlq	$2, %ymm0, %ymm5
	vpand	%ymm2, %ymm5, %ymm5
	vpand	%ymm2, %ymm0, %ymm0
	vpaddq	%ymm5, %ymm0, %ymm0	# x = (x&0x333...) + ((x>>2)&0x333...)
	vpsrlq	$4, %ymm0, %ymm5
	vpaddq	%ymm5, %ymm0, %ymm0
	vpand	%ymm3, %ymm0, %ymm0	# x = (x + (x>>4)) & 0x0f0f... :
					#   each byte = popcount of its byte
	vpsrlq	$8, %ymm0, %ymm5
	vpaddq	%ymm5, %ymm0, %ymm0	# x += x>>8
	vpsrlq	$16, %ymm0, %ymm5
	vpaddq	%ymm5, %ymm0, %ymm0	# x += x>>16
	vpsrlq	$32, %ymm0, %ymm5
	vpaddq	%ymm5, %ymm0, %ymm0	# x += x>>32 : lane totals
	vpand	%ymm4, %ymm0, %ymm0	# keep low byte per lane
	vmovdqu	%ymm0, (%rdx)		# counts[i..i+3] = popcounts
	addq	$32, %rsi
	addq	$32, %rdx
	decq	%rdi
	jne	.Lmain

	# scalar tail: %rsi/%rdx point at the first unprocessed element
	movabs	$0x5555555555555555, %r9
	movabs	$0x3333333333333333, %r10
	movabs	$0x0f0f0f0f0f0f0f0f, %r11
	movabs	$0x00000000000000ff, %r8
.Ltail_loop:
	movq	(%rsi), %rax		# x = a[i]
	movq	%rax, %r9		# (temporarily reuse r9 as scratch)
	shrq	$1, %r9
	movabs	$0x5555555555555555, %r8
	andq	%r8, %r9		# t = (x>>1) & 0x5555...
	subq	%r9, %rax		# x = x - t
	movq	%rax, %r9
	shrq	$2, %r9
	andq	%r10, %r9		# t = (x>>2) & 0x3333...
	andq	%r10, %rax		# x &= 0x3333...
	addq	%r9, %rax		# x = (x&0x333...) + ((x>>2)&0x333...)
	movq	%rax, %r9
	shrq	$4, %r9
	addq	%r9, %rax		# x += x>>4
	andq	%r11, %rax		# x &= 0x0f0f... :
					#   each byte = popcount of its byte
	movabs	$0x5555555555555555, %r8	# restore r8 = 0xff for final mask
	movabs	$0x00000000000000ff, %r8
	movq	%rax, %r9
	shrq	$8, %r9
	addq	%r9, %rax		# x += x>>8
	movq	%rax, %r9
	shrq	$16, %r9
	addq	%r9, %rax		# x += x>>16
	movq	%rax, %r9
	shrq	$32, %r9
	addq	%r9, %rax		# x += x>>32
	andq	%r8, %rax		# x &= 0xff : total popcount
	movq	%rax, (%rdx)		# counts[i] = popcount
	addq	$8, %rsi
	addq	$8, %rdx
	decq	%rcx
	jne	.Ltail_loop

	vzeroupper
	ret

	.section	.rodata
	.align	32
.Lmask55:
	.quad	0x5555555555555555
	.quad	0x5555555555555555
	.quad	0x5555555555555555
	.quad	0x5555555555555555
.Lmask33:
	.quad	0x3333333333333333
	.quad	0x3333333333333333
	.quad	0x3333333333333333
	.quad	0x3333333333333333
.Lmask0f:
	.quad	0x0f0f0f0f0f0f0f0f
	.quad	0x0f0f0f0f0f0f0f0f
	.quad	0x0f0f0f0f0f0f0f0f
	.quad	0x0f0f0f0f0f0f0f0f
.Lmaskff:
	.quad	0x00000000000000ff
	.quad	0x00000000000000ff
	.quad	0x00000000000000ff
	.quad	0x00000000000000ff
	.size	popcount, .-popcount
