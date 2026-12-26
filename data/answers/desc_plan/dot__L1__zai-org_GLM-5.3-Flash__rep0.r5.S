# double dot(long n, const double *x, const double *y)
# GNU assembler, AT&T syntax, x86-64 Linux, System V AMD64.
#
# n >= 1 (rdi), x in rsi, y in rdx; result returned in xmm0.
#
# Fix vs. previous attempt:
#   - The previous version used FMA3 (vfmadd231pd/vfmadd231sd), which is NOT
#     in the permitted instruction list (SSE2, AVX, AVX2) and faults on
#     machines without FMA. This version uses no FMA at all and, to rule
#     out any AVX/ymm aliasing or transition issue, uses only plain,
#     legacy-encoded SSE2 instructions:
#       xorpd, movupd, mulpd, addpd, movsd, mulsd, addsd, movapd, unpckhpd.
#   - The scalar accumulator is xmm0 itself, zeroed with a zeroing xorpd;
#     xmm1 is the only temp and is dead at every point it is redefined.
#
# Structure (all bounds derived from n at runtime):
#   - Pair loop: floor(n/2) iterations; iteration i handles elements
#     2i and 2i+1 as one xmm pair (lane 0 accumulates even products,
#     lane 1 odd products). Bytes touched: [8*2i, 8*2i+16) < 8n.
#   - If n is odd, the single leftover element is handled with a scalar
#     mulsd/addsd.
#   - Horizontal sum: total = lane0 + lane1 via movapd/unpckhpd/addsd.
	.text
	.globl	dot
	.type	dot, @function
	.p2align 4
dot:
	# Vector accumulator (two partial sums), starts at 0.
	xorpd	%xmm0, %xmm0

	# rcx = n >> 1 : number of complete 2-element blocks.
	mov	%rdi, %rcx
	shr	$1, %rcx

	# r8 = byte offset into x and y (0 .. 8n-8).
	xor	%r8d, %r8d

	test	%rcx, %rcx
	je	.Ltail
	.p2align 4
.Lpair_loop:
	movupd	(%rsi,%r8), %xmm1		# x[2i], x[2i+1]
	mulpd	(%rdx,%r8), %xmm1		# products x[2i]*y[2i], x[2i+1]*y[2i+1]
	addpd	%xmm1, %xmm0
	add	$16, %r8
	dec	%rcx
	jnz	.Lpair_loop

	# Scalar tail: exactly one element remains iff n is odd.
	# (rdi still holds n here; the loops never modify it.)
.Ltail:
	testl	$1, %edi
	je	.Lhsum
	movsd	(%rsi,%r8), %xmm1		# x[n-1]
	mulsd	(%rdx,%r8), %xmm1		# * y[n-1]
	addsd	%xmm1, %xmm0

	# Horizontal sum: xmm0 low lane = grand total (vector + tail).
.Lhsum:
	movapd	%xmm0, %xmm1
	unpckhpd %xmm1, %xmm1		# both lanes = high partial sum
	addsd	%xmm1, %xmm0		# low lane = full dot product
	ret

	.size	dot, .-dot
	.section	.note.GNU-stack,"",@progbits
