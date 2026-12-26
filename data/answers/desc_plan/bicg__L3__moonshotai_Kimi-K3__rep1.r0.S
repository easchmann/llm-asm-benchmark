	.text
	.globl	bicg
	.type	bicg, @function
# void bicg(long m, long n, const double *A, double *s, double *q,
#           const double *p, const double *r)
#
# rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p
# 7th argument r is at [rsp+8] on entry -> [rsp+24] after the two pushes.
bicg:
	pushq	%rbx
	pushq	%r12

	movq	%rdi, %rbx
	salq	$3, %rbx		# rbx = row stride of A in bytes = 8*m
	movq	%rdi, %r12
	andq	$-4, %r12		# r12 = m & -4 (4-wide vector trip count)

	# ---------------- Pass 1: q = A * p ----------------
	movq	%rdx, %rax		# rax = walking row pointer into A
	xorl	%r11d, %r11d		# i = 0
.Lp1_outer:
	vxorpd	%ymm0, %ymm0, %ymm0	# 4-lane accumulator
	xorl	%r10d, %r10d		# j = 0
.Lp1_vec:				# while (j < r12), step 4
	cmpq	%r12, %r10
	jge	.Lp1_hsum
	vmovupd	(%rax,%r10,8), %ymm1
	vmulpd	(%r9,%r10,8), %ymm1, %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0
	addq	$4, %r10
	jmp	.Lp1_vec
.Lp1_hsum:				# reduce ymm0 to a scalar in xmm0
	vextractf128	$1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0
	vunpckhpd	%xmm0, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
.Lp1_rem:				# while (j < m), step 1
	cmpq	%rdi, %r10
	jge	.Lp1_store
	vmovsd	(%rax,%r10,8), %xmm1
	vmulsd	(%r9,%r10,8), %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	incq	%r10
	jmp	.Lp1_rem
.Lp1_store:
	vmovsd	%xmm0, (%r8,%r11,8)	# q[i] = dot(A row i, p)
	addq	%rbx, %rax		# advance one row (8*m bytes)
	incq	%r11
	cmpq	%rsi, %r11
	jl	.Lp1_outer

	# ---------------- Pass 2a: s = 0 ----------------
	vxorpd	%ymm0, %ymm0, %ymm0	# zero; low lane xmm0 is scalar 0.0
	xorl	%ebx, %ebx		# j = 0 (stride role of rbx finished)
.Lp2z_vec:				# while (j < r12), step 4
	cmpq	%r12, %rbx
	jge	.Lp2z_rem
	vmovupd	%ymm0, (%rcx,%rbx,8)
	addq	$4, %rbx
	jmp	.Lp2z_vec
.Lp2z_rem:				# while (j < m), step 1
	cmpq	%rdi, %rbx
	jge	.Lp2_init
	vmovsd	%xmm0, (%rcx,%rbx,8)
	incq	%rbx
	jmp	.Lp2z_rem

	# ---------------- Pass 2b: s += A^T * r ----------------
.Lp2_init:
	movq	24(%rsp), %r10		# r10 = r pointer (stack argument)
	movq	%rdx, %rax		# rax = walking element pointer into A
	xorl	%r11d, %r11d		# i = 0
.Lp2_outer:
	vbroadcastsd	(%r10), %ymm3	# ymm3 = broadcast of r[i]
	xorl	%ebx, %ebx		# j = 0
.Lp2_vec:				# while (j < r12), step 4
	cmpq	%r12, %rbx
	jge	.Lp2_rem
	vmovupd	(%rax,%rbx,8), %ymm1
	vmulpd	%ymm3, %ymm1, %ymm1
	vaddpd	(%rcx,%rbx,8), %ymm1, %ymm1
	vmovupd	%ymm1, (%rcx,%rbx,8)	# s[j..j+3] += A[i][j..j+3] * r[i]
	addq	$4, %rbx
	jmp	.Lp2_vec
.Lp2_rem:				# while (j < m), step 1
	cmpq	%rdi, %rbx
	jge	.Lp2_next
	vmovsd	(%rax,%rbx,8), %xmm1
	vmulsd	%xmm3, %xmm1, %xmm1
	vaddsd	(%rcx,%rbx,8), %xmm1, %xmm1
	vmovsd	%xmm1, (%rcx,%rbx,8)	# s[j] += A[i][j] * r[i]
	incq	%rbx
	jmp	.Lp2_rem
.Lp2_next:
	# rbx == m at inner-loop exit (vector part exits at r12, remainder
	# runs to m; if m is a multiple of 4 then r12 == m already)
	leaq	(%rax,%rbx,8), %rax	# advance exactly one row (8*m bytes)
	addq	$8, %r10		# next r[i]
	incq	%r11
	cmpq	%rsi, %r11
	jl	.Lp2_outer

	vzeroupper
	popq	%r12
	popq	%rbx
	ret
	.size	bicg, .-bicg
	.section	.note.GNU-stack,"",@progbits
