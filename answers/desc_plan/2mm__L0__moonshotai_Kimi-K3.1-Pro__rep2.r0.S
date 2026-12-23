	.text
	.globl	mm2
	.type	mm2, @function
mm2:
	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	# Keep alpha scalar and beta broadcast in registers.
	vmovapd	%xmm0, %xmm15
	vbroadcastsd	%xmm1, %ymm14

	# Save the dimensions and base pointers in callee-saved registers.
	movq	%rdi, %r12		# ni
	movq	%rsi, %r13		# nj
	movq	%rdx, %r14		# nk (phase 1)
	movq	%rcx, %r15		# nl
	movq	%r8, %rbx		# tmp
	movq	%r9, %rbp		# A
	movq	56(%rsp), %r10		# B
	movq	%r13, %r11
	andq	$-4, %r11		# nj rounded down to a multiple of 4
	movq	%r13, %rdi
	shlq	$3, %rdi		# B row stride in bytes

	xorl	%esi, %esi		# i = 0

# Phase 1: tmp[i,j] = sum_k (alpha * A[i,k]) * B[k,j].
.Lphase1_row:
	# R8 = A row base, RCX = tmp row base.
	movq	%rsi, %rax
	imulq	%r14, %rax
	leaq	(%rbp,%rax,8), %r8
	movq	%rsi, %rax
	imulq	%r13, %rax
	leaq	(%rbx,%rax,8), %rcx

	xorl	%eax, %eax		# j = 0

.Lphase1_vector_test:
	cmpq	%r11, %rax
	jae	.Lphase1_tail_begin

	vxorpd	%ymm3, %ymm3, %ymm3
	leaq	(%r10,%rax,8), %r9	# &B[0,j]
	xorl	%edx, %edx		# k = 0

.Lphase1_vector_k:
	vmovsd	(%r8,%rdx,8), %xmm1
	vmulsd	%xmm1, %xmm15, %xmm1	# alpha * A[i,k]
	vbroadcastsd	%xmm1, %ymm1
	vmovupd	(%r9), %ymm2
	vmulpd	%ymm2, %ymm1, %ymm2
	vaddpd	%ymm2, %ymm3, %ymm3
	addq	%rdi, %r9
	incq	%rdx
	cmpq	%r14, %rdx
	jb	.Lphase1_vector_k

	vmovupd	%ymm3, (%rcx,%rax,8)
	addq	$4, %rax
	jmp	.Lphase1_vector_test

.Lphase1_tail_begin:
	movq	%r11, %rax		# j = nj rounded down to multiple of 4

.Lphase1_tail_test:
	cmpq	%r13, %rax
	jae	.Lphase1_row_done

	vxorpd	%xmm3, %xmm3, %xmm3
	leaq	(%r10,%rax,8), %r9	# &B[0,j]
	xorl	%edx, %edx		# k = 0

.Lphase1_tail_k:
	vmovsd	(%r8,%rdx,8), %xmm1
	vmulsd	%xmm1, %xmm15, %xmm1	# alpha * A[i,k]
	vmovsd	(%r9), %xmm2
	vmulsd	%xmm2, %xmm1, %xmm2
	vaddsd	%xmm2, %xmm3, %xmm3
	addq	%rdi, %r9
	incq	%rdx
	cmpq	%r14, %rdx
	jb	.Lphase1_tail_k

	vmovsd	%xmm3, (%rcx,%rax,8)
	incq	%rax
	jmp	.Lphase1_tail_test

.Lphase1_row_done:
	incq	%rsi
	cmpq	%r12, %rsi
	jb	.Lphase1_row

	# Set up phase 2.
	movq	64(%rsp), %r11		# C
	movq	72(%rsp), %rdi		# D
	movq	%r15, %r14
	shlq	$3, %r14		# C/D row stride in bytes
	movq	%r15, %r10
	andq	$-4, %r10		# nl rounded down to a multiple of 4
	xorl	%esi, %esi		# i = 0

# Phase 2: D[i,l] = beta*D[i,l] + sum_k tmp[i,k]*C[k,l].
.Lphase2_row:
	# RCX = tmp row base, R8 = D row base.
	movq	%rsi, %rax
	imulq	%r13, %rax
	leaq	(%rbx,%rax,8), %rcx
	movq	%rsi, %rax
	imulq	%r15, %rax
	leaq	(%rdi,%rax,8), %r8

	xorl	%eax, %eax		# l = 0

.Lphase2_vector_test:
	cmpq	%r10, %rax
	jae	.Lphase2_tail_begin

	vmovupd	(%r8,%rax,8), %ymm3
	vmulpd	%ymm14, %ymm3, %ymm3	# beta * old D values
	leaq	(%r11,%rax,8), %r9	# &C[0,l]
	xorl	%edx, %edx		# k = 0

.Lphase2_vector_k:
	vmovsd	(%rcx,%rdx,8), %xmm1
	vbroadcastsd	%xmm1, %ymm1
	vmovupd	(%r9), %ymm2
	vmulpd	%ymm2, %ymm1, %ymm2
	vaddpd	%ymm2, %ymm3, %ymm3
	addq	%r14, %r9
	incq	%rdx
	cmpq	%r13, %rdx
	jb	.Lphase2_vector_k

	vmovupd	%ymm3, (%r8,%rax,8)
	addq	$4, %rax
	jmp	.Lphase2_vector_test

.Lphase2_tail_begin:
	movq	%r10, %rax		# l = nl rounded down to multiple of 4

.Lphase2_tail_test:
	cmpq	%r15, %rax
	jae	.Lphase2_row_done

	vmovsd	(%r8,%rax,8), %xmm3
	vmulsd	%xmm14, %xmm3, %xmm3	# beta * old D element
	leaq	(%r11,%rax,8), %r9	# &C[0,l]
	xorl	%edx, %edx		# k = 0

.Lphase2_tail_k:
	vmovsd	(%rcx,%rdx,8), %xmm1
	vmovsd	(%r9), %xmm2
	vmulsd	%xmm2, %xmm1, %xmm2
	vaddsd	%xmm2, %xmm3, %xmm3
	addq	%r14, %r9
	incq	%rdx
	cmpq	%r13, %rdx
	jb	.Lphase2_tail_k

	vmovsd	%xmm3, (%r8,%rax,8)
	incq	%rax
	jmp	.Lphase2_tail_test

.Lphase2_row_done:
	incq	%rsi
	cmpq	%r12, %rsi
	jb	.Lphase2_row

	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret
	.size	mm2, .-mm2

	.section	.note.GNU-stack,"",@progbits
