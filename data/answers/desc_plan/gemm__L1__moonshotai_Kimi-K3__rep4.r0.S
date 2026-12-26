	.text
	.globl	gemm
	.type	gemm, @function

# void gemm(long ni, long nj, long nk, double alpha, double beta,
#           double *C, const double *A, const double *B)
#
# System V AMD64 argument registers:
#   rdi = ni, rsi = nj, rdx = nk
#   xmm0 = alpha, xmm1 = beta
#   rcx = C, r8 = A, r9 = B
#
# Register use inside:
#   r10 = nj*8 (byte stride of C rows and B rows)
#   rbx = &C[i][0]          rcx = &C[i][nj] (end of current C row)
#   r12 = &A[i][0]          r13 = i
#   r14 = k                 r15 = &B[k][0]
#   r8  = walking C pointer (per j-pass)
#   r11 = walking B pointer (per inner pass)
#   rax = scratch (loop bound test)
#   xmm0 = alpha   xmm1 = beta   xmm3 = (beta,beta)
#   xmm2 = (alpha*A[i][k], alpha*A[i][k])   xmm4/xmm5 = scratch

gemm:
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	leaq	(,%rsi,8), %r10		# r10 = nj * 8
	movq	%rcx, %rbx		# rbx = &C[0][0]
	movq	%r8, %r12		# r12 = &A[0][0]
	leaq	(%rbx,%r10), %rcx	# rcx = end of C row 0
	xorl	%r13d, %r13d		# i = 0

	movapd	%xmm1, %xmm3
	unpcklpd %xmm3, %xmm3		# xmm3 = (beta, beta)

.Louter_i:
	cmpq	%rdi, %r13
	jge	.Ldone

	/* ---- beta pass: C[i][j] = beta * C[i][j] for all j ---- */
	movq	%rbx, %r8
.Lbeta_vec:
	leaq	16(%r8), %rax
	cmpq	%rcx, %rax
	ja	.Lbeta_tail		# fewer than 2 doubles left
	movupd	(%r8), %xmm4
	mulpd	%xmm3, %xmm4
	movupd	%xmm4, (%r8)
	addq	$16, %r8
	jmp	.Lbeta_vec
.Lbeta_tail:
	cmpq	%rcx, %r8
	jae	.Lbeta_done		# at most one double remains
	movsd	(%r8), %xmm4
	mulsd	%xmm1, %xmm4
	movsd	%xmm4, (%r8)
.Lbeta_done:

	/* ---- accumulation: for k, C[i][j] += alpha*A[i][k]*B[k][j] ---- */
	xorl	%r14d, %r14d		# k = 0
	movq	%r9, %r15		# r15 = &B[0][0]
.Lloop_k:
	cmpq	%rdx, %r14
	jge	.Lk_done

	movsd	(%r12,%r14,8), %xmm2
	mulsd	%xmm0, %xmm2		# xmm2 = alpha * A[i][k]
	unpcklpd %xmm2, %xmm2		# xmm2 = (c, c)

	movq	%rbx, %r8		# walk C row
	movq	%r15, %r11		# walk B row k
.Linner_vec:
	leaq	16(%r8), %rax
	cmpq	%rcx, %rax
	ja	.Linner_tail
	movupd	(%r8), %xmm4		# C pair
	movupd	(%r11), %xmm5		# B pair
	mulpd	%xmm2, %xmm5		# B * c
	addpd	%xmm5, %xmm4		# C + B*c
	movupd	%xmm4, (%r8)
	addq	$16, %r8
	addq	$16, %r11
	jmp	.Linner_vec
.Linner_tail:
	cmpq	%rcx, %r8
	jae	.Linner_done		# at most one double remains
	movsd	(%r8), %xmm4
	movsd	(%r11), %xmm5
	mulsd	%xmm2, %xmm5
	addsd	%xmm5, %xmm4
	movsd	%xmm4, (%r8)
.Linner_done:
	addq	%r10, %r15		# r15 = &B[k+1][0]
	incq	%r14
	jmp	.Lloop_k
.Lk_done:

	addq	%r10, %rbx		# next C row
	addq	%r10, %rcx		# next C row end
	leaq	(%r12,%rdx,8), %r12	# next A row (stride nk*8)
	incq	%r13
	jmp	.Louter_i

.Ldone:
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret
	.size	gemm, .-gemm

	.section	.note.GNU-stack,"",@progbits
