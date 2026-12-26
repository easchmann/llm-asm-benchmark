	.text
	.globl	mm3
	.type	mm3, @function
	.p2align	4
mm3:
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	/*
	 * E = A * B
	 * p = ni (rdi), r = nk (rdx), q = nj (rsi)
	 * r13 = current E row, r14 = current A row, r12 = B base
	 * r11 = 8 * nj, r10 = nj rounded down to a multiple of 4
	 */
	xorl	%ebx, %ebx
	movq	56(%rsp), %r14
	movq	64(%rsp), %r12
	movq	%r9, %r13
	movq	%rsi, %r10
	andq	$-4, %r10
	leaq	0(, %rsi, 8), %r11

.Le_ab_row:
	movq	%r12, %r15
	xorl	%eax, %eax
	vxorpd	%ymm0, %ymm0, %ymm0

.Le_ab_zero_vector:
	cmpq	%r10, %rax
	jge	.Le_ab_zero_tail
	vmovupd	%ymm0, (%r13, %rax, 8)
	addq	$4, %rax
	jmp	.Le_ab_zero_vector

.Le_ab_zero_tail:
	cmpq	%rsi, %rax
	jge	.Le_ab_zero_done
	vmovsd	%xmm0, (%r13, %rax, 8)
	incq	%rax
	jmp	.Le_ab_zero_tail

.Le_ab_zero_done:
	xorl	%ebp, %ebp

.Le_ab_k_loop:
	cmpq	%rdx, %rbp
	jge	.Le_ab_row_done
	vbroadcastsd	(%r14, %rbp, 8), %ymm0
	xorl	%eax, %eax

.Le_ab_j_vector:
	cmpq	%r10, %rax
	jge	.Le_ab_j_tail
	vmovupd	(%r15, %rax, 8), %ymm1
	vmulpd	%ymm0, %ymm1, %ymm1
	vmovupd	(%r13, %rax, 8), %ymm2
	vaddpd	%ymm1, %ymm2, %ymm2
	vmovupd	%ymm2, (%r13, %rax, 8)
	addq	$4, %rax
	jmp	.Le_ab_j_vector

.Le_ab_j_tail:
	cmpq	%rsi, %rax
	jge	.Le_ab_k_done
	vmovsd	(%r15, %rax, 8), %xmm1
	vmulsd	%xmm0, %xmm1, %xmm1
	vmovsd	(%r13, %rax, 8), %xmm2
	vaddsd	%xmm1, %xmm2, %xmm2
	vmovsd	%xmm2, (%r13, %rax, 8)
	incq	%rax
	jmp	.Le_ab_j_tail

.Le_ab_k_done:
	incq	%rbp
	addq	%r11, %r15
	jmp	.Le_ab_k_loop

.Le_ab_row_done:
	addq	%r11, %r13
	leaq	(%r14, %rdx, 8), %r14
	incq	%rbx
	cmpq	%rdi, %rbx
	jl	.Le_ab_row

	/*
	 * F = C * D
	 * p = nj (rsi), r = nm (r8), q = nl (rcx)
	 * r13 = current F row, r14 = current C row, r12 = D base
	 * r11 = 8 * nl, r10 = nl rounded down to a multiple of 4
	 */
	xorl	%ebx, %ebx
	movq	72(%rsp), %r13
	movq	80(%rsp), %r14
	movq	88(%rsp), %r12
	movq	%rcx, %r10
	andq	$-4, %r10
	leaq	0(, %rcx, 8), %r11

.Lf_cd_row:
	movq	%r12, %r15
	xorl	%eax, %eax
	vxorpd	%ymm0, %ymm0, %ymm0

.Lf_cd_zero_vector:
	cmpq	%r10, %rax
	jge	.Lf_cd_zero_tail
	vmovupd	%ymm0, (%r13, %rax, 8)
	addq	$4, %rax
	jmp	.Lf_cd_zero_vector

.Lf_cd_zero_tail:
	cmpq	%rcx, %rax
	jge	.Lf_cd_zero_done
	vmovsd	%xmm0, (%r13, %rax, 8)
	incq	%rax
	jmp	.Lf_cd_zero_tail

.Lf_cd_zero_done:
	xorl	%ebp, %ebp

.Lf_cd_k_loop:
	cmpq	%r8, %rbp
	jge	.Lf_cd_row_done
	vbroadcastsd	(%r14, %rbp, 8), %ymm0
	xorl	%eax, %eax

.Lf_cd_j_vector:
	cmpq	%r10, %rax
	jge	.Lf_cd_j_tail
	vmovupd	(%r15, %rax, 8), %ymm1
	vmulpd	%ymm0, %ymm1, %ymm1
	vmovupd	(%r13, %rax, 8), %ymm2
	vaddpd	%ymm1, %ymm2, %ymm2
	vmovupd	%ymm2, (%r13, %rax, 8)
	addq	$4, %rax
	jmp	.Lf_cd_j_vector

.Lf_cd_j_tail:
	cmpq	%rcx, %rax
	jge	.Lf_cd_k_done
	vmovsd	(%r15, %rax, 8), %xmm1
	vmulsd	%xmm0, %xmm1, %xmm1
	vmovsd	(%r13, %rax, 8), %xmm2
	vaddsd	%xmm1, %xmm2, %xmm2
	vmovsd	%xmm2, (%r13, %rax, 8)
	incq	%rax
	jmp	.Lf_cd_j_tail

.Lf_cd_k_done:
	incq	%rbp
	addq	%r11, %r15
	jmp	.Lf_cd_k_loop

.Lf_cd_row_done:
	addq	%r11, %r13
	leaq	(%r14, %r8, 8), %r14
	incq	%rbx
	cmpq	%rsi, %rbx
	jl	.Lf_cd_row

	/*
	 * G = E * F
	 * p = ni (rdi), r = nj (rsi), q = nl (rcx)
	 * r13 = current G row, r14 = current E row, r12 = F base
	 * r11 = 8 * nl, r10 = nl rounded down to a multiple of 4
	 */
	xorl	%ebx, %ebx
	movq	96(%rsp), %r13
	movq	%r9, %r14
	movq	72(%rsp), %r12
	movq	%rcx, %r10
	andq	$-4, %r10
	leaq	0(, %rcx, 8), %r11

.Lg_ef_row:
	movq	%r12, %r15
	xorl	%eax, %eax
	vxorpd	%ymm0, %ymm0, %ymm0

.Lg_ef_zero_vector:
	cmpq	%r10, %rax
	jge	.Lg_ef_zero_tail
	vmovupd	%ymm0, (%r13, %rax, 8)
	addq	$4, %rax
	jmp	.Lg_ef_zero_vector

.Lg_ef_zero_tail:
	cmpq	%rcx, %rax
	jge	.Lg_ef_zero_done
	vmovsd	%xmm0, (%r13, %rax, 8)
	incq	%rax
	jmp	.Lg_ef_zero_tail

.Lg_ef_zero_done:
	xorl	%ebp, %ebp

.Lg_ef_k_loop:
	cmpq	%rsi, %rbp
	jge	.Lg_ef_row_done
	vbroadcastsd	(%r14, %rbp, 8), %ymm0
	xorl	%eax, %eax

.Lg_ef_j_vector:
	cmpq	%r10, %rax
	jge	.Lg_ef_j_tail
	vmovupd	(%r15, %rax, 8), %ymm1
	vmulpd	%ymm0, %ymm1, %ymm1
	vmovupd	(%r13, %rax, 8), %ymm2
	vaddpd	%ymm1, %ymm2, %ymm2
	vmovupd	%ymm2, (%r13, %rax, 8)
	addq	$4, %rax
	jmp	.Lg_ef_j_vector

.Lg_ef_j_tail:
	cmpq	%rcx, %rax
	jge	.Lg_ef_k_done
	vmovsd	(%r15, %rax, 8), %xmm1
	vmulsd	%xmm0, %xmm1, %xmm1
	vmovsd	(%r13, %rax, 8), %xmm2
	vaddsd	%xmm1, %xmm2, %xmm2
	vmovsd	%xmm2, (%r13, %rax, 8)
	incq	%rax
	jmp	.Lg_ef_j_tail

.Lg_ef_k_done:
	incq	%rbp
	addq	%r11, %r15
	jmp	.Lg_ef_k_loop

.Lg_ef_row_done:
	addq	%r11, %r13
	leaq	(%r14, %rsi, 8), %r14
	incq	%rbx
	cmpq	%rdi, %rbx
	jl	.Lg_ef_row

	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	vzeroupper
	ret

	.size	mm3, .-mm3
	.section	.note.GNU-stack,"",@progbits
