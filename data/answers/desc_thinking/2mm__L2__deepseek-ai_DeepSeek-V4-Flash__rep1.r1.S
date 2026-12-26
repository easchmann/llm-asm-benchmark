        .text
        .globl mm2

# void mm2(
#   long ni,      // rdi
#   long nj,      // rsi
#   long nk,      // rdx
#   long nl,      // rcx
#   double alpha, // xmm0
#   double beta,  // xmm1
#   double *tmp,  // r8
#   const double *A, // r9
#   const double *B, // 8(%rsp)
#   const double *C, // 16(%rsp)
#   double *D        // 24(%rsp)
# )

mm2:
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$8, %rsp

	movq	%rdi, %r13		# ni
	movq	%rsi, %r14		# nj
	movq	%rdx, %r15		# nk
	movq	%rcx, %r12		# nl
	movq	%r8, %rbx		# tmp
	movq	%r9, %r10		# A
	movq	16(%rbp), %r11		# B
	movq	24(%rbp), %rcx		# C
	movq	32(%rbp), %rdx		# D

	# ===== tmp = alpha*A*B =====
	xorl	%r8d, %r8d		# i = 0
.L_i1:
	cmpq	%r13, %r8
	jge	.L_i1_done

	xorl	%r9d, %r9d		# j = 0
.L_j1:
	cmpq	%r14, %r9
	jge	.L_j1_done

	# tmp[i*nj+j] = 0
	movq	%r8, %rax
	imulq	%r14, %rax
	addq	%r9, %rax
	leaq	(%rbx,%rax,8), %rsi	# &tmp[i,j]
	xorpd	%xmm2, %xmm2

	xorl	%edi, %edi		# k = 0
.L_k1:
	cmpq	%r15, %rdi
	jge	.L_k1_done

	# A[i*nk + k]
	movq	%r8, %rax
	imulq	%r15, %rax
	addq	%rdi, %rax
	movsd	(%r10,%rax,8), %xmm3

	# B[k*nj + j]
	movq	%rdi, %rax
	imulq	%r14, %rax
	addq	%r9, %rax
	movsd	(%r11,%rax,8), %xmm4

	mulsd	%xmm4, %xmm3
	mulsd	%xmm0, %xmm3
	addsd	%xmm3, %xmm2

	incq	%rdi
	jmp	.L_k1
.L_k1_done:
	movsd	%xmm2, (%rsi)
	incq	%r9
	jmp	.L_j1
.L_j1_done:
	incq	%r8
	jmp	.L_i1
.L_i1_done:

	# ===== D = tmp*C + beta*D =====
	xorl	%r8d, %r8d		# i = 0
.L_i2:
	cmpq	%r13, %r8
	jge	.L_done

	xorl	%r9d, %r9d		# j = 0
.L_j2:
	cmpq	%r12, %r9
	jge	.L_j2_done

	xorpd	%xmm2, %xmm2		# sum = 0
	xorl	%edi, %edi		# k = 0 (0..nj-1)
.L_k2:
	cmpq	%r14, %rdi
	jge	.L_k2_done

	# tmp[i*nj + k]
	movq	%r8, %rax
	imulq	%r14, %rax
	addq	%rdi, %rax
	movsd	(%rbx,%rax,8), %xmm3

	# C[k*nl + j]
	movq	%rdi, %rax
	imulq	%r12, %rax
	addq	%r9, %rax
	movsd	(%rcx,%rax,8), %xmm4

	mulsd	%xmm4, %xmm3
	addsd	%xmm3, %xmm2

	incq	%rdi
	jmp	.L_k2
.L_k2_done:
	# D[i*nl + j] = sum + beta*D[i*nl + j]
	movq	%r8, %rax
	imulq	%r12, %rax
	addq	%r9, %rax
	leaq	(%rdx,%rax,8), %rsi
	movsd	(%rsi), %xmm3
	mulsd	%xmm1, %xmm3
	addsd	%xmm3, %xmm2
	movsd	%xmm2, (%rsi)

	incq	%r9
	jmp	.L_j2
.L_j2_done:
	incq	%r8
	jmp	.L_i2

.L_done:
	addq	$8, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret
