	.text
	.globl	mm2
	.type	mm2, @function
mm2:
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$16, %rsp

	# Spill and broadcast alpha and beta.
	movsd	%xmm0, -48(%rbp)
	movsd	%xmm1, -56(%rbp)
	vbroadcastsd	-48(%rbp), %ymm14
	vbroadcastsd	-56(%rbp), %ymm15

	# Row strides in bytes and phase-1 vector limit.
	movq	%rsi, %r13
	shlq	$3, %r13		# r13 = nj * 8
	movq	%rcx, %r14
	shlq	$3, %r14		# r14 = nl * 8
	movq	%rsi, %r15
	andq	$-4, %r15		# r15 = J4

	movq	%r9, %rbx		# current A row
	movq	%r8, %r12		# current tmp row
	movq	%rdi, %r9		# outer-row countdown

.Lphase1_row:
	# Zero the current tmp row.
	xorl	%eax, %eax
	vxorpd	%ymm1, %ymm1, %ymm1
	testq	%r15, %r15
	je	.Lzero_tail_test

.Lzero_vector:
	vmovupd	%ymm1, (%r12,%rax,8)
	addq	$4, %rax
	cmpq	%r15, %rax
	jb	.Lzero_vector

.Lzero_tail_test:
	cmpq	%rsi, %rax
	jae	.Lzero_done

.Lzero_scalar:
	movq	$0, (%r12,%rax,8)
	incq	%rax
	cmpq	%rsi, %rax
	jb	.Lzero_scalar

.Lzero_done:
	# Accumulate tmp[i,j] += (alpha*A[i,k])*B[k,j].
	xorl	%r10d, %r10d		# k = 0
	movq	16(%rbp), %r11		# current B row = B

.Lphase1_k:
	vbroadcastsd	(%rbx,%r10,8), %ymm0
	vmulpd	%ymm14, %ymm0, %ymm0	# factor = alpha * A[i,k]

	xorl	%eax, %eax		# j = 0
	testq	%r15, %r15
	je	.Lphase1_tail_test

.Lphase1_vector:
	vmovupd	(%r12,%rax,8), %ymm1
	vmovupd	(%r11,%rax,8), %ymm2
	vmulpd	%ymm0, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm1, %ymm1
	vmovupd	%ymm1, (%r12,%rax,8)
	addq	$4, %rax
	cmpq	%r15, %rax
	jb	.Lphase1_vector

.Lphase1_tail_test:
	cmpq	%rsi, %rax
	jae	.Lphase1_next_k

.Lphase1_scalar:
	vmovsd	(%r11,%rax,8), %xmm1
	vmulsd	%xmm0, %xmm1, %xmm1
	vmovsd	(%r12,%rax,8), %xmm2
	vaddsd	%xmm1, %xmm2, %xmm2
	vmovsd	%xmm2, (%r12,%rax,8)
	incq	%rax
	cmpq	%rsi, %rax
	jb	.Lphase1_scalar

.Lphase1_next_k:
	addq	%r13, %r11		# next B row
	incq	%r10
	cmpq	%rdx, %r10
	jb	.Lphase1_k

	leaq	(%rbx,%rdx,8), %rbx	# next A row
	addq	%r13, %r12		# next tmp row
	decq	%r9
	jnz	.Lphase1_row

	# Phase 2: D = tmp*C + beta*D.
	movq	%r8, %r12		# restart at tmp[0,0]
	movq	32(%rbp), %r15		# current D row
	movq	%rdi, %r9		# outer-row countdown
	movq	%rcx, %rbx
	andq	$-4, %rbx		# rbx = L4

.Lphase2_row:
	# Scale the existing D row by beta.
	xorl	%eax, %eax		# l = 0
	testq	%rbx, %rbx
	je	.Lscale_tail_test

.Lscale_vector:
	vmovupd	(%r15,%rax,8), %ymm1
	vmulpd	%ymm15, %ymm1, %ymm1
	vmovupd	%ymm1, (%r15,%rax,8)
	addq	$4, %rax
	cmpq	%rbx, %rax
	jb	.Lscale_vector

.Lscale_tail_test:
	cmpq	%rcx, %rax
	jae	.Lscale_done

.Lscale_scalar:
	vmovsd	(%r15,%rax,8), %xmm1
	vmulsd	%xmm15, %xmm1, %xmm1
	vmovsd	%xmm1, (%r15,%rax,8)
	incq	%rax
	cmpq	%rcx, %rax
	jb	.Lscale_scalar

.Lscale_done:
	# Accumulate D[i,l] += tmp[i,j]*C[j,l].
	xorl	%r10d, %r10d		# j = 0
	movq	24(%rbp), %r11		# current C row = C

.Lphase2_j:
	vbroadcastsd	(%r12,%r10,8), %ymm0

	xorl	%eax, %eax		# l = 0
	testq	%rbx, %rbx
	je	.Lphase2_tail_test

.Lphase2_vector:
	vmovupd	(%r11,%rax,8), %ymm1
	vmovupd	(%r15,%rax,8), %ymm2
	vmulpd	%ymm0, %ymm1, %ymm1
	vaddpd	%ymm1, %ymm2, %ymm2
	vmovupd	%ymm2, (%r15,%rax,8)
	addq	$4, %rax
	cmpq	%rbx, %rax
	jb	.Lphase2_vector

.Lphase2_tail_test:
	cmpq	%rcx, %rax
	jae	.Lphase2_next_j

.Lphase2_scalar:
	vmovsd	(%r11,%rax,8), %xmm1
	vmulsd	%xmm0, %xmm1, %xmm1
	vmovsd	(%r15,%rax,8), %xmm2
	vaddsd	%xmm1, %xmm2, %xmm2
	vmovsd	%xmm2, (%r15,%rax,8)
	incq	%rax
	cmpq	%rcx, %rax
	jb	.Lphase2_scalar

.Lphase2_next_j:
	addq	%r14, %r11		# next C row
	incq	%r10
	cmpq	%rsi, %r10
	jb	.Lphase2_j

	addq	%r13, %r12		# next tmp row
	addq	%r14, %r15		# next D row
	decq	%r9
	jnz	.Lphase2_row

	vzeroupper
	addq	$16, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret
	.size	mm2, .-mm2

	.section	.note.GNU-stack,"",@progbits
