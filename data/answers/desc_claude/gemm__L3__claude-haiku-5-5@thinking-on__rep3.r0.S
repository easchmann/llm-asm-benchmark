	.text
	.globl	gemm
	.type	gemm, @function

# void gemm(long ni, long nj, long nk, double alpha, double beta,
#           double *C, const double *A, const double *B)
#
# Arguments:
#   rdi = ni, rsi = nj, rdx = nk
#   xmm0 = alpha, xmm1 = beta
#   rcx = C, r8 = A, r9 = B
#
# For each row i:
#   C[i][j] *= beta                     for all j
#   for k: a = alpha * A[i][k]
#          C[i][j] += a * B[k][j]       for all j
#
# Uses SSE2 (packed doubles, 2 elements at a time) with a scalar tail.

gemm:
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	%rdi, %r12			# r12 = ni
	movq	%rsi, %r13			# r13 = nj
	movq	%rdx, %r14			# r14 = nk

	unpcklpd	%xmm0, %xmm0		# xmm0 = {alpha, alpha}
	unpcklpd	%xmm1, %xmm1		# xmm1 = {beta, beta}

	xorq	%rbx, %rbx			# rbx = i
.Li_loop:
	cmpq	%r12, %rbx
	jge	.Ldone

	# r15 = &C[i][0] = C + i*nj
	movq	%rbx, %rax
	imulq	%r13, %rax
	leaq	(%rcx,%rax,8), %r15

	# r11 = &A[i][0] = A + i*nk
	movq	%rbx, %rax
	imulq	%r14, %rax
	leaq	(%r8,%rax,8), %r11

	# ---- C[i][:] *= beta ----
	xorq	%rbp, %rbp			# rbp = j
.Lscale2:
	leaq	2(%rbp), %rax
	cmpq	%r13, %rax
	jg	.Lscale1
	movupd	(%r15,%rbp,8), %xmm2
	mulpd	%xmm1, %xmm2
	movupd	%xmm2, (%r15,%rbp,8)
	addq	$2, %rbp
	jmp	.Lscale2
.Lscale1:
	cmpq	%r13, %rbp
	jge	.Lscale_done
	movsd	(%r15,%rbp,8), %xmm2
	mulsd	%xmm1, %xmm2
	movsd	%xmm2, (%r15,%rbp,8)
.Lscale_done:

	# ---- for k: C[i][:] += (alpha*A[i][k]) * B[k][:] ----
	xorq	%r10, %r10			# r10 = k
.Lk_loop:
	cmpq	%r14, %r10
	jge	.Lk_done

	movsd	(%r11,%r10,8), %xmm2		# A[i][k]
	mulsd	%xmm0, %xmm2			# a = alpha * A[i][k]
	unpcklpd	%xmm2, %xmm2		# xmm2 = {a, a}

	# rdx = &B[k][0] = B + k*nj
	movq	%r10, %rax
	imulq	%r13, %rax
	leaq	(%r9,%rax,8), %rdx

	xorq	%rbp, %rbp			# rbp = j
.Lj2:
	leaq	2(%rbp), %rax
	cmpq	%r13, %rax
	jg	.Lj1
	movupd	(%rdx,%rbp,8), %xmm3		# B[k][j..j+1]
	mulpd	%xmm2, %xmm3			# a * B[k][j..j+1]
	movupd	(%r15,%rbp,8), %xmm4		# C[i][j..j+1]
	addpd	%xmm3, %xmm4
	movupd	%xmm4, (%r15,%rbp,8)
	addq	$2, %rbp
	jmp	.Lj2
.Lj1:
	cmpq	%r13, %rbp
	jge	.Lk_next
	movsd	(%rdx,%rbp,8), %xmm3
	mulsd	%xmm2, %xmm3
	movsd	(%r15,%rbp,8), %xmm4
	addsd	%xmm3, %xmm4
	movsd	%xmm4, (%r15,%rbp,8)
.Lk_next:
	incq	%r10
	jmp	.Lk_loop
.Lk_done:

	incq	%rbx
	jmp	.Li_loop

.Ldone:
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret

	.size	gemm, .-gemm

	.section	.note.GNU-stack,"",@progbits
