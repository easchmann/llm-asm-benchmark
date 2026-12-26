	.text
	.globl gemm
	.type gemm, @function

gemm:
	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	pushq	%r11
	pushq	%r10
	pushq	%r9
	pushq	%r8
	pushq	%rcx

	movq	96(%rsp), %r15		# r15 = A
	movq	104(%rsp), %r14		# r14 = B

	movq	%rdi, %rbx			# rbx = ni
	movq	%rsi, %r12			# r12 = nj
	movq	%rdx, %r13			# r13 = nk
	movq	%rcx, %rcx			# rcx = alpha bits
	movq	%r8, %r8			# r8 = beta bits
	movq	%r9, %r9			# r9 = C

	movq	%rcx, %xmm0
	vbroadcastsd %xmm0, %ymm4
	vmovdqu	%ymm4, %xmm5

	movq	%r8, %xmm0
	vbroadcastsd %xmm0, %ymm7
	vmovdqu	%ymm7, %xmm6

	movq	%r13, %rax
	shlq	$3, %rax
	movq	%rax, %r11			# r11 = nk * 8

	movq	%r12, %rax
	shlq	$3, %rax
	movq	%rax, %r10			# r10 = nj * 8

	movq	$0, %rcx			# i = 0

.L_loop_i:
	cmpq	%rbx, %rcx
	jge	.L_end_i

	movq	%rcx, %rax
	imulq	%r11, %rax, %rax
	addq	%r15, %rax
	movq	%rax, %r8			# r8 = A_row

	movq	%rcx, %rax
	imulq	%r10, %rax, %rax
	addq	%r9, %rax
	movq	%rax, %r10			# r10 = C_row

	movq	$0, %rax			# j = 0

.L_loop_j:
	cmpq	%r12, %rax
	jge	.L_next_i

	movq	%r12, %rdx
	subq	%rax, %rdx
	cmpq	$4, %rdx
	jl	.L_scalar_j

	lea	(%r10, %rax, 8), %rdx
	vmovups	(%rdx), %ymm1
	vxorpd	%ymm0, %ymm0, %ymm0

	movq	$0, %r9
	lea	(%r14, %rax, 8), %rdx

.L_vec_k:
	cmpq	%r13, %r9
	jge	.L_vec_k_end

	movsd	(%r8, %r9, 8), %xmm2
	vbroadcastsd %xmm2, %ymm2
	vmovups	(%rdx), %ymm3
	vmulpd	%ymm3, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0

	incq	%r9
	addq	%r10, %rdx
	jmp	.L_vec_k

.L_vec_k_end:
	vmulpd	%ymm4, %ymm0, %ymm0
	vmulpd	%ymm7, %ymm1, %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0

	lea	(%r10, %rax, 8), %rdx
	vmovups	%ymm0, (%rdx)

	addq	$4, %rax
	jmp	.L_loop_j

.L_scalar_j:
	lea	(%r10, %rax, 8), %rdx
	movsd	(%rdx), %xmm1
	vxorpd	%xmm0, %xmm0, %xmm0

	movq	$0, %r9
	lea	(%r14, %rax, 8), %rdx

.L_scalar_k:
	cmpq	%r13, %r9
	jge	.L_scalar_k_end

	movsd	(%r8, %r9, 8), %xmm2
	movsd	(%rdx), %xmm3
	vmulsd	%xmm3, %xmm2, %xmm2
	vaddsd	%xmm2, %xmm0, %xmm0

	incq	%r9
	addq	%r10, %rdx
	jmp	.L_scalar_k

.L_scalar_k_end:
	vmulsd	%xmm5, %xmm0, %xmm0
	vmulsd	%xmm6, %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0

	lea	(%r10, %rax, 8), %rdx
	movsd	%xmm0, (%rdx)

	incq	%rax
	jmp	.L_loop_j

.L_next_i:
	incq	%rcx
	jmp	.L_loop_i

.L_end_i:
	popq	%rcx
	popq	%r8
	popq	%r9
	popq	%r10
	popq	%r11
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

	.size gemm, .-gemm
	.section .note.GNU-stack,"",@progbits
