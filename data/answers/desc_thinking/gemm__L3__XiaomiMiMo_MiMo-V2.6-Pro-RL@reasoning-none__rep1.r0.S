	.text
	.globl	gemm
	.p2align	4, 0x90
	.type	gemm, @function

# ============================================================================
# Software Pipelining / Loop Order strategy:
#   Computes C(i,j) += alpha * sum_k A(i,k) * B(k,j)
#   for i in rows, for j in cols (ij kernel):
#     acc = C[i,j] * beta
#     for k in 0..nk:
#        acc += A[i,k] * B[k,j]
#        C[i,j] = acc
#
# This avoids potential overflow cases with NaNs or Infs if we were to
# incrementally add to C[i,j]. (e.g., (-Inf * 0) + Inf = NaN regardless of beta)
#
#   CPU registers usage (ij kernel):
#     rdi (ni), rsi (nj), rdx (nk)
#     xmm0 = alpha, xmm1 = beta
#     rcx = ptr to C, r8 = ptr to A, r9 = ptr to B
#     r10 = loop index i (0 .. ni-1)
#     r11 = loop index j (0 .. nj-1)
#     rax = pointer to C[i,j] row i start base
#     r12 = pointer to A[i,0] = base A + i * nk * 8
#
# ============================================================================

gemm:
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$8, %rsp             # alignment

	movq	%rdi, %r13           # r13 = ni
	movq	%rsi, %r14           # r14 = nj
	movq	%rdx, %r15           # r15 = nk

	# fast path: if beta == 0.0 and alpha == 0.0, simply zero out C
	# if alpha == 0.0 and beta == 1.0, return immediately
	xorpd	%xmm2, %xmm2         # xmm2 = 0.0
	ucomisd	%xmm2, %xmm0		# compare alpha to 0.0
	jne	.L_start_without_shortcut
	je	.L_shortcut

.L_shortcut:
	# alpha == 0.0
	movsd	.L_const_one(%rip), %xmm3
	ucomisd	%xmm3, %xmm1		# compare beta to 1.0
	je	.L_return

	# if beta == 0.0: zero out C (multiply C[i,j] *= 0.0 -> introduces NaNs if C has Infs/NaNs, we want exact zeroing)
	ucomisd	%xmm2, %xmm1
	jne	.L_mult_loop_prep
	# β == 0.0: simple zeroing
	movq	%r13, %rax           # rax = ni
	imulq	%r14, %rax           # rax = ni * nj
	xorq	%r10, %r10
	xorpd	%xmm2, %xmm2
.L_zeroing_loop:
	cmpq	%r10, %rax
	jbe	.L_return
	movsd	%xmm2, (%rcx, %r10, 8)
	incq	%r10
	jmp	.L_zeroing_loop

.L_mult_loop_prep:
	# beta != 0, alpha == 0 -> only scale C *= beta
	movq	%r13, %rax           # rax = ni * nj
	imulq	%r14, %rax
	xorq	%r10, %r10
.L_mult_loop:
	cmpq	%r10, %rax
	jbe	.L_return
	movsd	(%rcx, %r10, 8), %xmm2
	mulsd	%xmm1, %xmm2
	movsd	%xmm2, (%rcx, %r10, 8)
	incq	%r10
	jmp	.L_mult_loop

.L_start_without_shortcut:
	# We have ni >= 1, nj >= 1, nk >= 1
	# compute outer loop by i (rows of A and C)
.L_i_loop:
	cmpq	%r10, %r13           # i < ni?
	jle	.L_i_done

	xorq	%r11, %r11           # reset j to 0

	jmp	.L_j_loop

.L_j_loop:
	cmpq	%r11, %r14           # j < nj?
	jle	.L_j_done

	# compute pointer to C[i,j]
	movq	%r10, %rax
	imulq	%r14, %rax           # i * nj
	addq	%r11, %rax           # i * nj + j
	leaq	(%rcx, %rax, 8), %rbx  # rbx = &C[i,j] (reserved as destination pointer)

	# compute pointer to A[i,0]
	movq	%r10, %rax
	imulq	%r15, %rax           # i * nk
	leaq	(%r8, %rax, 8), %rbp  # rbp = &A[i,0]

	# compute pointer to B[0,j]
	leaq	(%r9, %r11, 8), %r12  # r12 = &B[0,j]

	# load initial value from C[i,j] scaled by beta
	movsd	(%rbx), %xmm2
	mulsd	%xmm1, %xmm2         # xmm2 = beta * C[i,j]

	# iterate over nk
	xorq	%rax, %rax           # rax = k = 0
	movsd	.L_const_zero(%rip), %xmm4   # acc = 0.0
	movsd	%xmm2, %xmm4

.L_k_loop:
	cmpq	%rax, %r15           # k < nk?
	jle	.L_k_done

	# load A[i,k]
	movsd	(%rbp, %rax, 8), %xmm3
	# load B[k,j]
	# address = r12 + k * (nj * 8)
	movq	%r14, %rdx
	shlq	$3, %rdx             # rdx = nj * 8
	imulq	%rax, %rdx           # rdx = k * nj * 8
	addq	%r12, %rdx           # rdx = &B[k,j]
	movsd	(%rdx), %xmm5

	mulsd	%xmm3, %xmm5
	addsd	%xmm5, %xmm4

	incq	%rax
	jmp	.L_k_loop

.L_k_done:
	# scale acc by alpha: C[i,j] = alpha * acc
	mulsd	%xmm0, %xmm4
	movsd	%xmm4, (%rbx)

	incq	%r11
	jmp	.L_j_loop

.L_j_done:
	incq	%r10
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
.L_const_zero:
	.long	0
	.long	0x00000000        # 0.0 double
.L_const_one:
	.long	0
	.long	0x3ff00000        # 1.0 double

	.section	.note.GNU-stack,"",@progbits
