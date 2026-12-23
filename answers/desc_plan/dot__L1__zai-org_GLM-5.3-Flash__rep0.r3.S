# double dot(long n, const double *x, const double *y)
# GNU assembler, AT&T syntax, System V AMD64, Linux.
# n: rdi (>= 1), x: rsi, y: rdx; result in xmm0.
#
# Register plan (strictly separated groups so no 128-bit write can
# clobber a 256-bit accumulator):
#   ymm0..ymm3      : four independent vector accumulators (chains)
#   ymm4..ymm7      : load temps in the vector phases (x chunk / y chunk)
#   xmm4, xmm5      : scalar tail temps (x[i], y[i]) - NOT accumulators
#   xmm6            : scalar tail accumulator
#   xmm1            : reduction temp, used only after ymm0..ymm3 are consumed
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

	vmovupd	32(%rsi,%rbx), %ymm6
	vmovupd	32(%rdx,%rbx), %ymm7
	vfmadd231pd	%ymm7, %ymm6, %ymm1

	vmovupd	64(%rsi,%rbx), %ymm4
	vmovupd	64(%rdx,%rbx), %ymm5
	vfmadd231pd	%ymm5, %ymm4, %ymm2

	vmovupd	96(%rsi,%rbx), %ymm6
	vmovupd	96(%rdx,%rbx), %ymm7
	vfmadd231pd	%ymm7, %ymm6, %ymm3

	# Second 16-element half: chunks at rbx + 128/160/192/224
	vmovupd	128(%rsi,%rbx), %ymm4
	vmovupd	128(%rdx,%rbx), %ymm5
	vfmadd231pd	%ymm5, %ymm4, %ymm0

	vmovupd	160(%rsi,%rbx), %ymm6
	vmovupd	160(%rdx,%rbx), %ymm7
	vfmadd231pd	%ymm7, %ymm6, %ymm1

	vmovupd	192(%rsi,%rbx), %ymm4
	vmovupd	192(%rdx,%rbx), %ymm5
	vfmadd231pd	%ymm5, %ymm4, %ymm2

	vmovupd	224(%rsi,%rbx), %ymm6
	vmovupd	224(%rdx,%rbx), %ymm7
	vfmadd231pd	%ymm7, %ymm6, %ymm3

	add	$256, %rbx
	dec	%rcx
	jnz	.Lmain_loop

	# ---------------- Phase 2: one extra 16-element block if leftover >= 16 ----------------
.Lphase2:
	# r8 = n & 31 (in [0,31]); rdi still holds n here.
	mov	%rdi, %r8
	and	$31, %r8
	testl	$16, %r8d
	je	.Lphase3

	vmovupd	(%rsi,%rbx), %ymm4
	vmovupd	(%rdx,%rbx), %ymm5
	vfmadd231pd	%ymm5, %ymm4, %ymm0

	vmovupd	32(%rsi,%rbx), %ymm6
	vmovupd	32(%rdx,%rbx), %ymm7
	vfmadd231pd	%ymm7, %ymm6, %ymm1

	vmovupd	64(%rsi,%rbx), %ymm4
	vmovupd	64(%rdx,%rbx), %ymm5
	vfmadd231pd	%ymm5, %ymm4, %ymm2

	vmovupd	96(%rsi,%rbx), %ymm6
	vmovupd	96(%rdx,%rbx), %ymm7
	vfmadd231pd	%ymm7, %ymm6, %ymm3

	add	$128, %rbx

	# ---------------- Phase 3: scalar tail, 0..15 elements ----------------
	# Uses xmm4/xmm5 as temps and xmm6 as accumulator; none of these
	# alias the vector accumulators ymm0..ymm3.
.Lphase3:
	cmp	%rax, %rbx
	jae	.Lreduce
.Ltail_loop:
	vmovsd	(%rsi,%rbx), %xmm4
	vmovsd	(%rdx,%rbx), %xmm5
	vmulsd	%xmm5, %xmm4, %xmm4		# xmm4 = x[i] * y[i]
	vaddsd	%xmm4, %xmm6, %xmm6		# S += product
	add	$8, %rbx
	cmp	%rax, %rbx
	jb	.Ltail_loop

	# ---------------- Final horizontal reduction ----------------
	# Chains are consumed here, so reusing xmm1 (low half of ymm1) is safe.
.Lreduce:
	vaddpd	%ymm1, %ymm0, %ymm0
	vaddpd	%ymm2, %ymm0, %ymm0
	vaddpd	%ymm3, %ymm0, %ymm0
	# ymm0 low lane  = chain1+chain3 pair sums; high lane = chain2+chain4 pair sums
	vextractf128	$1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0		# lanes: [q1+q3, q2+q4]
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
