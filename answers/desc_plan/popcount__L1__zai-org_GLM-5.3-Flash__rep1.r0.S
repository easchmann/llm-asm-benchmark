# void popcount(long n, const unsigned long *a, long *counts)
#
# System V AMD64: rdi = n (>= 1), rsi = a, rdx = counts (output only).
# a and counts do not overlap; counts is write-only.
#
# Main path: AVX2, 4 qwords per iteration, SWAR popcount per 64-bit lane.
# Tail: scalar SWAR loop with the identical arithmetic.
# The POPCNT instruction is deliberately not used (SSE4.2/ABM is outside
# the allowed SSE2/AVX/AVX2 feature set).
# Leaf function: no calls, no stack frame, only caller-saved registers
# (rax, rcx, rdx, rsi, rdi, r8-r11 and ymm0-ymm7).

	.text
	.globl	popcount
	.type	popcount, @function
popcount:
	# rcx = n & 3  -> tail element count (0..3)
	mov	rcx, rdi
	and	rcx, 3
	# rdi = n >> 2 -> number of 4-element groups
	shr	rdi, 2
	# rsi = running pointer into a; rdx = running pointer into counts.

	# load per-qword masks once
	vmovdqa	ymm1, [rip+.Lmask55]
	vmovdqa	ymm2, [rip+.Lmask33]
	vmovdqa	ymm3, [rip+.Lmask0f]
	vmovdqa	ymm4, [rip+.Lmaskff]

.Lmain:						# process 4 elements
	vmovdqu	ymm0, [rsi]			# x  = a[i..i+3]
	vpsrlq	ymm5, ymm0, 1
	vpand	ymm5, ymm5, ymm1
	vpsubq	ymm0, ymm0, ymm5		# x -= (x>>1) & 0x5555...
	vpsrlq	ymm5, ymm0, 2
	vpand	ymm5, ymm5, ymm2
	vpand	ymm0, ymm0, ymm2
	vpaddq	ymm0, ymm0, ymm5		# x = (x&0x333...) + ((x>>2)&0x333...)
	vpsrlq	ymm5, ymm0, 4
	vpaddq	ymm0, ymm0, ymm5
	vpand	ymm0, ymm0, ymm3		# x = (x + (x>>4)) & 0x0f0f... :
						#   each byte = popcount of its byte
	vpsrlq	ymm5, ymm0, 8
	vpaddq	ymm0, ymm0, ymm5		# x += x>>8
	vpsrlq	ymm5, ymm0, 16
	vpaddq	ymm0, ymm0, ymm5		# x += x>>16
	vpsrlq	ymm5, ymm0, 32
	vpaddq	ymm0, ymm0, ymm5		# x += x>>32 : lane totals
	vpand	ymm0, ymm0, ymm4		# keep low byte per lane
	vmovdqu	[rdx], ymm0			# counts[i..i+3] = popcounts
	add	rsi, 32
	add	rdx, 32
	dec	rdi
	jne	.Lmain

	# scalar tail: rsi/rdx point at the first unprocessed element
	movabs	r11, 0x00000000000000ff		# final mask
.Ltail_loop:
	mov	rax, [rsi]			# x  = a[i]
	mov	r8,  rax			# t = x
	shr	r8,  1
	movabs	r9,  0x5555555555555555
	and	r8,  r9				# t = (x>>1) & 0x5555...
	sub	rax, r8				# x = x - t
	movabs	r9,  0x3333333333333333
	mov	r8,  rax
	shr	r8,  2
	and	r8,  r9				# t = (x>>2) & 0x3333...
	and	rax, r9				# x &= 0x3333...
	add	rax, r8				# x = (x&0x333...) + ((x>>2)&0x333...)
	mov	r8,  rax
	shr	r8,  4
	add	rax, r8				# x += x>>4
	movabs	r9,  0x0f0f0f0f0f0f0f0f
	and	rax, r9				# x &= 0x0f0f... :
						#   each byte = popcount of its byte
	mov	r8,  rax
	shr	r8,  8
	add	rax, r8				# x += x>>8
	mov	r8,  rax
	shr	r8,  16
	add	rax, r8				# x += x>>16
	mov	r8,  rax
	shr	r8,  32
	add	rax, r8				# x += x>>32
	and	rax, r11			# x &= 0xff : total popcount
	mov	[rdx], rax			# counts[i] = popcount
	add	rsi, 8
	add	rdx, 8
	dec	rcx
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
