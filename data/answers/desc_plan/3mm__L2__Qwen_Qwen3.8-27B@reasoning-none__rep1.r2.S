	.text
	.globl mm3
	.type mm3, @function
mm3:
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$32, %rsp

	movq	%rdi, %r12
	movq	%rsi, %r13
	movq	%rdx, %r14
	movq	%rcx, %r15
	movq	%r8,	%rbx
	movq	%r9,	%r11
	movq	8(%rbp), %r9
	movq	16(%rbp), %r8
	movq	24(%rbp), %r10
	movq	32(%rbp), %rax
	movq	40(%rbp), %rdx
	movq	48(%rbp), %rsi

	movq	%rax, 0(%rsp)
	movq	%rdx, 8(%rsp)
	movq	%rsi, 16(%rsp)

	# Phase 1: E = A*B
	movq	$0, %rdi
	movq	%r12, %rcx
	jmp .p1_i_check
.p1_i:
	cmpq	%rcx, %rdi
	jge	.p1_i_done
	movq	%rdi, %rax
	imulq	%r14, %rax
	movq	%r9, %r9
	leaq	(%r9, %rax, 8), %rax
	movq	%rax, 24(%rsp)
	movq	%rdi, %rax
	imulq	%r13, %rax
	leaq	(%r11, %rax, 8), %rax
	movq	%rax, 32(%rsp)
	movq	$0, %rsi
	movq	%r13, %rcx
	jmp .p1_j_check
.p1_j:
	cmpq	%rcx, %rsi
	jge	.p1_j_done
	vxorps	%xmm0, %xmm0, %xmm0
	movq	$0, %r8
	movq	%r14, %rdx
	jmp .p1_k_check
.p1_k:
	cmpq	%rdx, %r8
	jge	.p1_k_done
	movq	24(%rsp), %rax
	leaq	(%rax, %r8, 8), %rax
	movsd	(%rax), %xmm1
	movq	%r8, %rax
	imulq	%r13, %rax
	addq	%rsi, %rax
	movq	16(%rbp), %rcx
	leaq	(%rcx, %rax, 8), %rcx
	movsd	(%rcx), %xmm2
	vmulsd	%xmm1, %xmm2, %xmm2
	vaddsd	%xmm2, %xmm0, %xmm0
	incq	%r8
	jmp	.p1_k_check
.p1_k_done:
	movq	32(%rsp), %rax
	leaq	(%rax, %rsi, 8), %rax
	movsd	%xmm0, (%rax)
	incq	%rsi
	jmp	.p1_j
.p1_j_check:
	incq	%rsi
	jmp	.p1_j
.p1_j_done:
	incq	%rdi
	jmp	.p1_i
.p1_i_check:
	incq	%rdi
	jmp	.p1_i
.p1_i_done:

	# Phase 2: F = C*D
	movq	0(%rsp), %rax
	movq	8(%rsp), %rdx
	movq	$0, %rsi
	movq	%r13, %rcx
	jmp .p2_j_check
.p2_j:
	cmpq	%rcx, %rsi
	jge	.p2_j_done
	movq	%rsi, %rax
	imulq	%rbx, %rax
	leaq	(%rax, %rax, 0), %rax
	movq	0(%rsp), %r9
	leaq	(%r9, %rax, 8), %r9
	movq	%rsi, %rax
	imulq	%r15, %rax
	leaq	(%r10, %rax, 8), %rax
	movq	$0, %r8
	movq	%r15, %rcx
	jmp .p2_l_check
.p2_l:
	cmpq	%rcx, %r8
	jge	.p2_l_done
	vxorps	%xmm0, %xmm0, %xmm0
	movq	$0, %rax
	movq	%rbx, %rdx
	jmp .p2_m_check
.p2_m:
	cmpq	%rdx, %rax
	jge	.p2_m_done
	leaq	(%r9, %rax, 8), %rdx
	movsd	(%rdx), %xmm1
	movq	%rax, %rax
	imulq	%r15, %rax
	addq	%r8, %rax
	movq	8(%rsp), %rcx
	leaq	(%rcx, %rax, 8), %rcx
	movsd	(%rcx), %xmm2
	vmulsd	%xmm1, %xmm2, %xmm2
	vaddsd	%xmm2, %xmm0, %xmm0
	incq	%rax
	jmp	.p2_m_check
.p2_m_done:
	leaq	(%rax, %r8, 8), %rax
	movsd	%xmm0, (%rax)
	incq	%r8
	jmp	.p2_l
.p2_l_check:
	incq	%r8
	jmp	.p2_l
.p2_l_done:
	incq	%rsi
	jmp	.p2_j
.p2_j_check:
	incq	%rsi
	jmp	.p2_j
.p2_j_done:

	# Phase 3: G = E*F
	movq	16(%rsp), %rsi
	movq	$0, %rdi
	movq	%r12, %rcx
	jmp .p3_i_check
.p3_i:
	cmpq	%rcx, %rdi
	jge	.p3_i_done
	movq	%rdi, %rax
	imulq	%r13, %rax
	leaq	(%r11, %rax, 8), %rax
	movq	%rax, 24(%rsp)
	movq	%rdi, %rax
	imulq	%r15, %rax
	leaq	(%rsi, %rax, 8), %rax
	movq	%rax, 32(%rsp)
	movq	$0, %r8
	movq	%r15, %rcx
	jmp .p3_l_check
.p3_l:
	cmpq	%rcx, %r8
	jge	.p3_l_done
	vxorps	%xmm0, %xmm0, %xmm0
	movq	$0, %rsi
	movq	%r13, %rax
	jmp .p3_j_check
.p3_j:
	cmpq	%rax, %rsi
	jge	.p3_j_done
	movq	24(%rsp), %rax
	leaq	(%rax, %rsi, 8), %rax
	movsd	(%rax), %xmm1
	movq	%rsi, %rax
	imulq	%r15, %rax
	addq	%r8, %rax
	leaq	(%r10, %rax, 8), %rax
	movsd	(%rax), %xmm2
	vmulsd	%xmm1, %xmm2, %xmm2
	vaddsd	%xmm2, %xmm0, %xmm0
	incq	%rsi
	jmp	.p3_j
.p3_j_check:
	incq	%rsi
	jmp	.p3_j
.p3_j_done:
	movq	32(%rsp), %rax
	leaq	(%rax, %r8, 8), %rax
	movsd	%xmm0, (%rax)
	incq	%r8
	jmp	.p3_l
.p3_l_check:
	incq	%r8
	jmp	.p3_l
.p3_l_done:
	incq	%rdi
	jmp	.p3_i
.p3_i_check:
	incq	%rdi
	jmp	.p3_i
.p3_i_done:

.done:
	leaveq
	ret

	.size mm3, .-mm3
