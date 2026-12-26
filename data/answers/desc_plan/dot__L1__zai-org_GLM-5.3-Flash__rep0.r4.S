# double dot(long n, const double *x, const double *y)
# GNU assembler, AT&T syntax, System V AMD64, Linux.
# n: rdi (>= 1), x: rsi, y: rdx; result in xmm0.
#
# Bug fix vs. previous version: the main vector loop used ymm6/ymm7 as
# load temporaries, which clobbered xmm6 — the scalar-tail accumulator
# — with array data, corrupting the final sum. The scalar accumulator
# stays in xmm6 and the main loop now uses only ymm8..ymm13 as
# temporaries, which never alias xmm6/ymm7 (see below).
#
# Register plan:
#   ymm0..ymm3      : four independent vector accumulators (chains)
#   ymm4, ymm5      : load temps (half 1)
#   ymm8, ymm9      : load temps (half 1)
#   ymm10, ymm11    : load temps (half 2)
#   ymm12, ymm13    : load temps (half 2)
#   xmm6            : scalar tail accumulator (low half of ymm6 unused
#                     by any vector phase, so it is never clobbered)
#   xmm1, xmm2      : scalar tail temps / reduction temp (xmm1 is only
#                     used in the reduction after ymm1 chain is consumed)
#   rbx             : byte cursor into x and y (callee-saved, saved)
#   rcx             : main loop trip count m2 = n >> 5
#   rax             : byte end bound 8*n
#   r8              : leftover count n & 31
	.text
	.globl	dot
	.type	dot, @function
	.p2align 4
dot:
	# Entry: rsp % 16 == 8. push rbp -> 0, push rbx -> 8, sub 8 -> 0.
	push	%rbp
	mov	%rsp, %rbp
	push	%rbx
	sub	$8, %rsp

	# Scalar tail accumulator S = 0.
	vxorpd	%xmm6, %xmm6, %xmm6

	# Vector accumulators = 0 (four independent chains).
	vxorpd	%ymm0, %ymm0, %ymm0
	vxorpd	%ymm1, %ymm1, %ymm1
	vxorpd	%ymm2, %ymm2, %ymm2
	vxorpd	%ymm3, %ymm3, %ymm3

	# rax = 8*n : byte bound where the scalar tail stops.
	mov	%rdi, %rax
	shl	$3, %rax

	# rcx = n >> 5 : main-loop trip count (32 doubles per iteration).
	mov	%rdi, %rcx
	shr	$5, %rcx

	# rbx = byte cursor into both arrays, starts at 0.
	xor	%ebx, %ebx

	# ---------------- Phase 1: main vector loop, 32 doubles / iteration ----------------
	test	%rcx, %rcx
	je	.Lphase2
.Lmain_loop:
	# First 16-element half: chunks at rbx + 0/32/64/96
	vmovupd	(%rsi,%rbx), %ymm4
	vmovupd	(%rdx,%rbx), %ymm5
	vfmadd231pd	%ymm5, %ymm4, %ymm0

	vmovupd	32(%rsi,%rbx), %ymm8
	vmovupd	32(%rdx,%rbx), %ymm9
	vfmadd231pd	%ymm9, %ymm8, %ymm1

	vmovupd	64(%rsi,%rbx), %ymm4
	vmovupd	64(%rdx,%rbx), %ymm5
	vfmadd231pd	%ymm5, %ymm4, %ymm2

	vmovupd	96(%rsi,%rbx), %ymm8
	vmovupd	96(%rdx,%rbx), %ymm9
	vfmadd231pd	%ymm9, %ymm8, %ymm3

	# Second 16-element half: chunks at rbx + 128/160/192/224
	vmovupd	128(%rsi,%rbx), %ymm10
	vmovupd	128(%rdx,%rbx), %ymm12
	vfmadd231pd	%ymm12, %ymm10, %ymm0

	vmovupd	160(%rsi,%rbx), %ymm11
	vmovupd	160(%rdx,%rbx), %ymm13
	vfmadd231pd	%ymm13, %ymm11, %ymm1

	vmovupd	192(%rsi,%rbx), %ymm10
	vmovupd	192(%rdx,%rbx), %ymm12
	vfmadd231pd	%ymm12, %ymm10, %ymm2

	vmovupd	224(%rsi,%rbx), %ymm11
	vmovupd	224(%rdx,%rbx), %ymm13
	vfmadd231pd	%ymm13, %ymm11, %ymm3

	add	$256, %rbx
	dec	%rcx
	jnz	.Lmain_loop

	# ---------------- Phase 2: one extra 16-element block if leftover >= 16 ----------------
	# Temps ymm4/ymm5 and ymm8/ymm9 are dead here, safe to reuse.
.Lphase2:
	# r8 = n & 31 (in [0,31]); rdi still holds n here.
	mov	%rdi, %r8
	and	$31, %r8
	testl	$16, %r8d
	je	.Lphase3

	vmovupd	(%rsi,%rbx), %ymm4
	vmovupd	(%rdx,%rbx), %ymm5
	vfmadd231pd	%ymm5, %ymm4, %ymm0

	vmovupd	32(%rsi,%rbx), %ymm8
	vmovupd	32(%rdx,%rbx), %ymm9
	vfmadd231pd	%ymm9, %ymm8, %ymm1

	vmovupd	64(%rsi,%rbx), %ymm4
	vmovupd	64(%rdx,%rbx), %ymm5
	vfmadd231pd	%ymm5, %ymm4, %ymm2

	vmovupd	96(%rsi,%rbx), %ymm8
	vmovupd	96(%rdx,%rbx), %ymm9
	vfmadd231pd	%ymm9, %ymm8, %ymm3

	add	$128, %rbx

	# ---------------- Phase 3: scalar tail, 0..15 elements ----------------
	# Uses xmm1/xmm2 as temps and xmm6 as accumulator.
.Lphase3:
	cmp	%rax, %rbx
	jae	.Lreduce
.Ltail_loop:
	vmovsd	(%rsi,%rbx), %xmm1
	vmovsd	(%rdx,%rbx), %xmm2
	vmulsd	%xmm2, %xmm1, %xmm1		# xmm1 = x[i] * y[i]
	vaddsd	%xmm1, %xmm6, %xmm6		# S += product
	add	$8, %rbx
	cmp	%rax, %rbx
	jb	.Ltail_loop

	# ---------------- Final horizontal reduction ----------------
	# Chains are consumed here, so reusing xmm1 (as a temp) is safe.
.Lreduce:
	vaddpd	%ymm1, %ymm0, %ymm0
	vaddpd	%ymm2, %ymm0, %ymm0
	vaddpd	%ymm3, %ymm0, %ymm0
	# ymm0 now holds the four partial sums in its four lanes.
	vextractf128	$1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0		# lanes: pair sums
	vhaddpd	%xmm0, %xmm0, %xmm0		# both lanes = grand vector total
	vaddsd	%xmm6, %xmm0, %xmm0		# add scalar tail sum -> result

	# Epilogue
	add	$8, %rsp
	pop	%rbx
	pop	%rbp
	vzeroupper
	ret

	.size	dot, .-dot
	.section	.note.GNU-stack,"",@progbits
