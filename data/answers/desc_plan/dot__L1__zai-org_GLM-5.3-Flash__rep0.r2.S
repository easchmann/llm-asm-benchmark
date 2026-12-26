# double dot(long n, const double *x, const double *y)
# AT&T syntax, System V AMD64, GNU assembler.
# n: rdi (>= 1), x: rsi, y: rdx; result in xmm0.
#
# NOTE: the scalar tail accumulator must NOT live in xmm0, because the
# low 128 bits of ymm0 (vector chain 1) alias xmm0. The scalar
# accumulator therefore lives in xmm14, and is moved into xmm0 at the end.

	.text
	.globl	dot
	.type	dot, @function
dot:
	# Prologue: entry rsp%16==8 -> after push rbp: 0, after push rbx: 8, after sub 8: 0
	push	%rbp
	mov	%rsp, %rbp
	push	%rbx
	sub	$8, %rsp

	# Scalar accumulator S = 0 (in xmm14, not xmm0!)
	vxorpd	%xmm14, %xmm14, %xmm14

	# Vector accumulators (four independent chains)
	vxorpd	%ymm0, %ymm0, %ymm0
	vxorpd	%ymm1, %ymm1, %ymm1
	vxorpd	%ymm2, %ymm2, %ymm2
	vxorpd	%ymm3, %ymm3, %ymm3

	# m2 = n >> 5  (main loop trip count, 32 doubles per iteration)
	mov	%rdi, %rcx
	shr	$5, %rcx

	# rPrime = n & 31  (leftover count after main loop)
	mov	%rdi, %r8
	and	$31, %r8

	# rax = 8*n  (byte bound for the scalar tail)
	mov	%rdi, %rax
	shl	$3, %rax

	# rbx = byte cursor into x and y, starts at 0
	xor	%ebx, %ebx

	# ---------------- Phase 1: main vector loop, 32 doubles per iteration ----------------
	test	%rcx, %rcx
	je	.Lphase2
.Lmain_loop:
	# first 16-element half: chunks at rbx + 0/32/64/96
	vmovupd	(%rsi,%rbx), %ymm4
	vmovupd	(%rdx,%rbx), %ymm8
	vfmadd231pd	%ymm8, %ymm4, %ymm0

	vmovupd	32(%rsi,%rbx), %ymm5
	vmovupd	32(%rdx,%rbx), %ymm9
	vfmadd231pd	%ymm9, %ymm5, %ymm1

	vmovupd	64(%rsi,%rbx), %ymm6
	vmovupd	64(%rdx,%rbx), %ymm10
	vfmadd231pd	%ymm10, %ymm6, %ymm2

	vmovupd	96(%rsi,%rbx), %ymm7
	vmovupd	96(%rdx,%rbx), %ymm11
	vfmadd231pd	%ymm11, %ymm7, %ymm3

	# second 16-element half: chunks at rbx + 128/160/192/224
	vmovupd	128(%rsi,%rbx), %ymm4
	vmovupd	128(%rdx,%rbx), %ymm8
	vfmadd231pd	%ymm8, %ymm4, %ymm0

	vmovupd	160(%rsi,%rbx), %ymm5
	vmovupd	160(%rdx,%rbx), %ymm9
	vfmadd231pd	%ymm9, %ymm5, %ymm1

	vmovupd	192(%rsi,%rbx), %ymm6
	vmovupd	192(%rdx,%rbx), %ymm10
	vfmadd231pd	%ymm10, %ymm6, %ymm2

	vmovupd	224(%rsi,%rbx), %ymm7
	vmovupd	224(%rdx,%rbx), %ymm11
	vfmadd231pd	%ymm11, %ymm7, %ymm3

	add	$256, %rbx
	dec	%rcx
	jnz	.Lmain_loop

	# ---------------- Phase 2: one extra 16-element block if (rPrime & 16) ----------------
.Lphase2:
	test	$16, %r8b
	je	.Lphase3

	vmovupd	(%rsi,%rbx), %ymm4
	vmovupd	(%rdx,%rbx), %ymm8
	vfmadd231pd	%ymm8, %ymm4, %ymm0

	vmovupd	32(%rsi,%rbx), %ymm5
	vmovupd	32(%rdx,%rbx), %ymm9
	vfmadd231pd	%ymm9, %ymm5, %ymm1

	vmovupd	64(%rsi,%rbx), %ymm6
	vmovupd	64(%rdx,%rbx), %ymm10
	vfmadd231pd	%ymm10, %ymm6, %ymm2

	vmovupd	96(%rsi,%rbx), %ymm7
	vmovupd	96(%rdx,%rbx), %ymm11
	vfmadd231pd	%ymm11, %ymm7, %ymm3

	add	$128, %rbx

	# ---------------- Phase 3: scalar tail, 0..15 elements ----------------
.Lphase3:
	cmp	%rax, %rbx
	jae	.Lreduce
.Ltail_loop:
	vmovsd	(%rsi,%rbx), %xmm1
	vmovsd	(%rdx,%rbx), %xmm2
	vfmadd231sd	%xmm2, %xmm1, %xmm14
	add	$8, %rbx
	cmp	%rax, %rbx
	jb	.Ltail_loop

	# ---------------- Final horizontal reduction ----------------
.Lreduce:
	vaddpd	%ymm1, %ymm0, %ymm0
	vaddpd	%ymm2, %ymm0, %ymm0
	vaddpd	%ymm3, %ymm0, %ymm0
	vextractf128	$1, %ymm0, %xmm1
	vaddpd	%xmm0, %xmm1, %xmm1
	vhaddpd	%xmm1, %xmm1, %xmm1
	# xmm1 lane 0 now holds the full vector total; add the scalar tail sum
	vaddsd	%xmm14, %xmm1, %xmm0

	# Epilogue
	add	$8, %rsp
	pop	%rbx
	pop	%rbp
	vzeroupper
	ret

	.size	dot, .-dot
	.section	.note.GNU-stack,"",@progbits
