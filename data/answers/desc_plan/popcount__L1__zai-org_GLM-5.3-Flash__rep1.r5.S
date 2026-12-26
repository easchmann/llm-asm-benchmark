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
#
# Loop structure: both loops are guarded with an explicit pre-loop test,
# so a zero iteration count skips the body entirely (essential for
# n < 4, where the vector count is 0, and for n % 4 == 0, where the
# tail count is 0).
#
# Register note: the scalar tail counter lives in %r11 because %rcx is
# used as a scratch register inside the tail loop.

	.text
	.globl	popcount
	.type	popcount, @function
popcount:
	movq	%rdi, %r11
	andq	$3, %r11		# tail element count = n & 3
	shrq	$2, %rdi		# vector group count = n >> 2

	vmovdqa	.Lmask55(%rip), %ymm1
	vmovdqa	.Lmask33(%rip), %ymm2
	vmovdqa	.Lmask0f(%rip), %ymm3
	vmovdqa	.Lmaskff(%rip), %ymm4

	testq	%rdi, %rdi		# skip vector loop entirely if n < 4
	je	.Ltail_setup

.Lmain:					# process 4 elements per iteration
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
	vpand	%ymm3, %ymm0, %ymm0	# each byte now holds its byte popcount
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

.Ltail_setup:
	# scalar tail: %rsi/%rdx point at the first unprocessed element
	movabs	$0x5555555555555555, %r8
	movabs	$0x3333333333333333, %r9
	movabs	$0x0f0f0f0f0f0f0f0f, %r10
	testq	%r11, %r11		# skip tail loop if n % 4 == 0
	je	.Ldone
.Ltail_loop:
	movq	(%rsi), %rax		# x = a[i]
	movq	%rax, %rcx
	shrq	$1, %rcx
	andq	%r8, %rcx
	subq	%rcx, %rax		# x = x - ((x>>1) & 0x5555...)
	movq	%rax, %rcx
	shrq	$2, %rcx
	andq	%r9, %rcx
	andq	%r9, %rax
	addq	%rcx, %rax		# x = (x&0x333...) + ((x>>2)&0x333...)
	movq	%rax, %rcx
	shrq	$4, %rcx
	addq	%rcx, %rax
	andq	%r10, %rax		# each byte now holds its byte popcount
	movq	%rax, %rcx
	shrq	$8, %rcx
	addq	%rcx, %rax		# x += x>>8
	movq	%rax, %rcx
	shrq	$16, %rcx
	addq	%rcx, %rax		# x += x>>16
	movq	%rax, %rcx
	shrq	$32, %rcx
	addq	%rcx, %rax		# x += x>>32
	andq	$255, %rax		# x &= 0xff : total popcount
	movq	%rax, (%rdx)		# counts[i] = popcount
	addq	$8, %rsi
	addq	$8, %rdx
	decq	%r11
	jne	.Ltail_loop

.Ldone:
	vzeroupper
	ret
	.size	popcount, .-popcount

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
