	.text
	.globl	gemver
	.type	gemver, @function
gemver:
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	# Save alpha/beta BEFORE any vector work: xmm0/xmm1 alias ymm0/ymm1,
	# which are used as scratch below.  No calls are made, so xmm8-xmm15
	# stay live across the whole function.
	vmovapd	%xmm0, %xmm8		# xmm8 = alpha
	vmovapd	%xmm1, %xmm9		# xmm9 = beta

	# Argument setup.
	#   rdi=n->rbx, rsi=A->r12, rdx=u1->r13, rcx=v1->r14,
	#   r8=u2->r15, r9=v2->rbp. Stack args now at +56/+64/+72/+80.
	movq	%rdi, %rbx		# n
	movq	%rsi, %r12		# A
	movq	%rdx, %r13		# u1
	movq	%rcx, %r14		# v1
	movq	%r8,  %r15		# u2
	movq	%r9,  %rbp		# v2
	movq	56(%rsp), %r10		# w
	movq	64(%rsp), %r11		# x
	movq	72(%rsp), %rdi		# y
	movq	80(%rsp), %rsi		# z

	movq	%rbx, %r8
	shlq	$3, %r8			# r8  = nbytes  = 8*n
	movq	%rbx, %r9
	andq	$-4, %r9
	shlq	$3, %r9			# r9  = vlimit  = 8*(n & ~3)

	# ---------------------------------------------------------------
	# Phase 1: A = A + u1*v1^T + u2*v2^T
	# rax = i, rdx = running row pointer (A + i*n*8)
	# ---------------------------------------------------------------
	movq	%r12, %rdx
	xorl	%eax, %eax
.Lp1_outer:
	vbroadcastsd (%r13,%rax,8), %ymm4	# u1[i]
	vbroadcastsd (%r15,%rax,8), %ymm5	# u2[i]
	vmovsd	(%r13,%rax,8), %xmm6		# scalar copies for tail
	vmovsd	(%r15,%rax,8), %xmm7
	xorl	%ecx, %ecx
.Lp1_vec:
	cmpq	%r9, %rcx
	jae	.Lp1_tail
	vmovupd	(%r14,%rcx), %ymm0
	vmulpd	%ymm4, %ymm0, %ymm0		# u1[i]*v1[j..j+3]
	vmovupd	(%rbp,%rcx), %ymm1
	vmulpd	%ymm5, %ymm1, %ymm1		# u2[i]*v2[j..j+3]
	vaddpd	%ymm1, %ymm0, %ymm0
	vmovupd	(%rdx,%rcx), %ymm2
	vaddpd	%ymm0, %ymm2, %ymm2
	vmovupd	%ymm2, (%rdx,%rcx)
	addq	$32, %rcx
	jmp	.Lp1_vec
.Lp1_tail:
	cmpq	%r8, %rcx
	jae	.Lp1_next
	vmovsd	(%rdx,%rcx), %xmm2		# A[i][j]
	vmovsd	(%r14,%rcx), %xmm3
	vmulsd	%xmm6, %xmm3, %xmm3		# u1[i]*v1[j]
	vaddsd	%xmm3, %xmm2, %xmm2
	vmovsd	(%rbp,%rcx), %xmm3
	vmulsd	%xmm7, %xmm3, %xmm3		# u2[i]*v2[j]
	vaddsd	%xmm3, %xmm2, %xmm2
	vmovsd	%xmm2, (%rdx,%rcx)
	addq	$8, %rcx
	jmp	.Lp1_tail
.Lp1_next:
	addq	%r8, %rdx
	incq	%rax
	cmpq	%rbx, %rax
	jb	.Lp1_outer

	# ---------------------------------------------------------------
	# Phase 2a: x = x + z  (flat elementwise pass)
	# ---------------------------------------------------------------
	xorl	%ecx, %ecx
.Lp2a_vec:
	cmpq	%r9, %rcx
	jae	.Lp2a_tail
	vmovupd	(%r11,%rcx), %ymm0
	vaddpd	(%rsi,%rcx), %ymm0, %ymm0
	vmovupd	%ymm0, (%r11,%rcx)
	addq	$32, %rcx
	jmp	.Lp2a_vec
.Lp2a_tail:
	cmpq	%r8, %rcx
	jae	.Lp2b_init
	vmovsd	(%r11,%rcx), %xmm2
	vaddsd	(%rsi,%rcx), %xmm2, %xmm2
	vmovsd	%xmm2, (%r11,%rcx)
	addq	$8, %rcx
	jmp	.Lp2a_tail

	# ---------------------------------------------------------------
	# Phase 2b: x = x + beta*A^T*y  (row-sweep form):
	#   for each row j:  x[k] += (beta*y[j]) * A[j][k]  for all k
	# rax = j, rdx = running row pointer
	# ---------------------------------------------------------------
.Lp2b_init:
	movq	%r12, %rdx
	xorl	%eax, %eax
.Lp2b_outer:
	vmulsd	(%rdi,%rax,8), %xmm9, %xmm6	# xmm6 = beta*y[j]
	vbroadcastsd %xmm6, %ymm5		# AVX2 reg-broadcast
	xorl	%ecx, %ecx
.Lp2b_vec:
	cmpq	%r9, %rcx
	jae	.Lp2b_tail
	vmovupd	(%rdx,%rcx), %ymm0
	vmulpd	%ymm5, %ymm0, %ymm0
	vaddpd	(%r11,%rcx), %ymm0, %ymm0
	vmovupd	%ymm0, (%r11,%rcx)
	addq	$32, %rcx
	jmp	.Lp2b_vec
.Lp2b_tail:
	cmpq	%r8, %rcx
	jae	.Lp2b_next
	vmovsd	(%rdx,%rcx), %xmm2
	vmulsd	%xmm6, %xmm2, %xmm2
	vaddsd	(%r11,%rcx), %xmm2, %xmm2
	vmovsd	%xmm2, (%r11,%rcx)
	addq	$8, %rcx
	jmp	.Lp2b_tail
.Lp2b_next:
	addq	%r8, %rdx
	incq	%rax
	cmpq	%rbx, %rax
	jb	.Lp2b_outer

	# ---------------------------------------------------------------
	# Phase 3: w = w + alpha*A*x   (per-row dot product, 2 accumulators)
	# r13 = pairlimit = 8*(n & ~7) (u1 dead), rax = i, rdx = row ptr
	# ---------------------------------------------------------------
	movq	%rbx, %r13
	andq	$-8, %r13
	shlq	$3, %r13
	movq	%r12, %rdx
	xorl	%eax, %eax
.Lp3_outer:
	vxorpd	%ymm4, %ymm4, %ymm4
	vxorpd	%ymm5, %ymm5, %ymm5
	xorl	%ecx, %ecx
.Lp3_vec:
	cmpq	%r13, %rcx
	jae	.Lp3_rem
	vmovupd	(%rdx,%rcx), %ymm0
	vmulpd	(%r11,%rcx), %ymm0, %ymm0
	vaddpd	%ymm0, %ymm4, %ymm4
	vmovupd	32(%rdx,%rcx), %ymm1
	vmulpd	32(%r11,%rcx), %ymm1, %ymm1
	vaddpd	%ymm1, %ymm5, %ymm5
	addq	$64, %rcx
	jmp	.Lp3_vec
.Lp3_rem:
	testq	$4, %rbx			# one leftover 4-wide group?
	je	.Lp3_hsum
	vmovupd	(%rdx,%rcx), %ymm0
	vmulpd	(%r11,%rcx), %ymm0, %ymm0
	vaddpd	%ymm0, %ymm4, %ymm4
	addq	$32, %rcx
.Lp3_hsum:
	vaddpd	%ymm5, %ymm4, %ymm4		# merge accumulators
	vextractf128 $1, %ymm4, %xmm5		# high 128 bits
	vaddpd	%xmm5, %xmm4, %xmm4		# 4 lanes -> 2 lanes
	vunpckhpd %xmm4, %xmm4, %xmm5		# lane 1 into lane 0 of xmm5
	vaddsd	%xmm5, %xmm4, %xmm4		# scalar partial sum in xmm4
.Lp3_tail:
	cmpq	%r8, %rcx
	jae	.Lp3_store
	vmovsd	(%rdx,%rcx), %xmm2
	vmulsd	(%r11,%rcx), %xmm2, %xmm2
	vaddsd	%xmm2, %xmm4, %xmm4
	addq	$8, %rcx
	jmp	.Lp3_tail
.Lp3_store:
	vmulsd	%xmm8, %xmm4, %xmm4		# alpha * dot
	vaddsd	(%r10,%rax,8), %xmm4, %xmm4	# += w[i]
	vmovsd	%xmm4, (%r10,%rax,8)
	addq	%r8, %rdx
	incq	%rax
	cmpq	%rbx, %rax
	jb	.Lp3_outer

	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret
	.size	gemver, .-gemver

	.section	.note.GNU-stack,"",@progbits
