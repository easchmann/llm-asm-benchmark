	.text
	.globl	gemm
	.p2align	4, 0x90
	.type	gemm, @function

# ============================================================================
# gemm(ni, nj, nk, alpha, beta, C, A, B)
#   Computes C := alpha*A*B + beta*C
#   A: ni x nk (row-major), B: nk x nj (row-major), C: ni x nj (row-major)
#
# Register usage:
#   rdi = ni, rsi = nj, rdx = nk
#   xmm0 = alpha, xmm1 = beta
#   rcx = C, r8 = A, r9 = B
#   r13 = i, r11 = j, rax = k
#   rbx = &C[i,j], rbp = &A[i,0], r12 = &B[0,j]
#   r14 = nj, r15 = nk
# ============================================================================

gemm:
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$8, %rsp

	movq	%rsi, %r14
	movq	%rdx, %r15

	# If alpha == 0: C := beta * C (special-case 0 to give exact zeros)
	xorpd	%xmm2, %xmm2
	ucomisd	%xmm2, %xmm0
	jne	.L_full_compute
	# alpha == 0
	movsd	.L_const_one(%rip), %xmm3
	ucomisd	%xmm3, %xmm1
	je	.L_return
	ucomisd	%xmm2, %xmm1
	jne	.L_scale_loop_prep
	# beta == 0: zero out C (UNSIGNED compare below handles that count is nbr of elems; we just write loops)
	jmp	.L_zero_loop_prep

.L_zero_loop_prep:
	movq	%rdi, %rax
	imulq	%rsi, %rax
	xorq	%r10, %r10
	xorpd	%xmm2, %xmm2
.L_zero_loop:
	cmpq	%rax, %r10
	jae	.L_return
	movsd	%xmm2, (%rcx, %r10, 8)
	incq	%r10
	jmp	.L_zero_loop

.L_scale_loop_prep:
	movq	%rdi, %rax
	imulq	%rsi, %rax
	xorq	%r10, %r10
.L_scale_loop:
	cmpq	%rax, %r10
	jae	.L_return
	movsd	(%rcx, %r10, 8), %xmm2
	mulsd	%xmm1, %xmm2
	movsd	%xmm2, (%rcx, %r10, 8)
	incq	%r10
	jmp	.L_scale_loop

.L_full_compute:
	xorq	%r13, %r13
.L_i_loop:
	cmpq	%rdi, %r13
	jae	.L_i_done

	# Precompute &A[i,0] = A + (i*nk)*8
	movq	%r13, %rax
	imulq	%r15, %rax
	leaq	(%r8, %rax, 8), %rbp

	xorq	%r11, %r11
.L_j_loop:
	cmpq	%rsi, %r11
	jae	.L_j_done

	# &C[i,j] = C + (i*nj + j)*8
	movq	%r13, %rax
	imulq	%r14, %rax
	addq	%r11, %rax
	leaq	(%rcx, %rax, 8), %rbx

	# &B[0,j] = B + j*8
	leaq	(%r9, %r11, 8), %r12

	# acc = beta * C[i,j]
	movsd	(%rbx), %xmm4
	mulsd	%xmm1, %xmm4

	# inner loop over k
	xorq	%rax, %rax
.L_k_loop:
	cmpq	%r15, %rax
	jae	.L_k_done

	movsd	(%rbp, %rax, 8), %xmm5

	# &B[k,j] = r12 + (k*nj)*8
	movq	%r14, %rdx
	imulq	%rax, %rdx
	leaq	(%r12, %rdx, 8), %r10
	movsd	(%r10), %xmm6

	mulsd	%xmm5, %xmm6
	addsd	%xmm6, %xmm4

	incq	%rax
	jmp	.L_k_loop

.L_k_done:
	mulsd	%xmm0, %xmm4
	movsd	%xmm4, (%rbx)

	incq	%r11
	jmp	.L_j_loop

.L_j_done:
	incq	%r13
	jmp	.L_i_loop

.L_i_done:
.L_return:
	addq	$8, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	retq

	.section	.rodata.cst8,"aM",@progbits,8
	.align	8
.L_const_one:
	.quad	0x3ff0000000000000

	.section	.note.GNU-stack,"",@progbits
