	.text
	.globl	syrk
	.type	syrk, @function

# void syrk(long n, long m, double alpha, double beta,
#           double *C, const double *A)
#
# Computes C = alpha*A*A^T + beta*C on the lower triangle of C (j <= i only).
#
# System V AMD64 arguments:
#   rdi = n, rsi = m, xmm0 = alpha, xmm1 = beta, rdx = C, rcx = A
#
# Register allocation after the prologue:
#   r12 = n              r13 = m
#   r14 = 8*m (A row stride, bytes)
#   r15 = 8*n (C row stride, bytes)
#   rdi = bound8 = m & ~7   (element bound of 8-wide phase)
#   rsi = bound4 = m & ~3   (element bound of 4-wide phase)
#   rbx = i (outer index)   rbp = j (inner index, j <= i)
#   r8  = &A[i][0]          r9  = &A[j][0]
#   r10 = &C[i][0]
#   rax = k (element index inside the dot product)
#   rcx = A base            rdx = C base
#   xmm0 = alpha (read-only)  xmm1 = beta (read-only)
#   ymm2, ymm3 = 4-wide accumulators (two dependency chains)
#   ymm4, ymm5 = vector load/multiply temporaries
#   xmm3 = reduction scratch, xmm4 = scalar/C temporary

syrk:
	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	%rdi, %r12		# r12 = n
	movq	%rsi, %r13		# r13 = m
	leaq	0(,%rsi,8), %r14	# r14 = 8*m  (A row stride)
	leaq	0(,%rdi,8), %r15	# r15 = 8*n  (C row stride)
	movq	%r13, %rdi
	andq	$-8, %rdi		# rdi = bound8 = m & ~7
	movq	%r13, %rsi
	andq	$-4, %rsi		# rsi = bound4 = m & ~3

	movq	%rcx, %r8		# r8 = &A[0][0]
	movq	%rdx, %r10		# r10 = &C[0][0]
	xorl	%ebx, %ebx		# i = 0

.Louter_loop:
	xorl	%ebp, %ebp		# j = 0
	movq	%rcx, %r9		# r9 = &A[0][0]

.Linner_loop:
	# ---- dot product of A rows i and j: sum_{k<m} A[i][k]*A[j][k] ----
	vxorpd	%ymm2, %ymm2, %ymm2	# acc1 = 0
	vxorpd	%ymm3, %ymm3, %ymm3	# acc2 = 0
	xorl	%eax, %eax		# k = 0

	# Phase 1: 8 elements per iteration while k + 8 <= m
	cmpq	%rdi, %rax		# if k >= bound8, skip
	jge	.Lphase2
	.p2align 4
.Lphase1_loop:
	vmovupd	(%r8,%rax,8), %ymm4
	vmulpd	(%r9,%rax,8), %ymm4, %ymm4
	vmovupd	32(%r8,%rax,8), %ymm5
	vmulpd	32(%r9,%rax,8), %ymm5, %ymm5
	vaddpd	%ymm4, %ymm2, %ymm2
	vaddpd	%ymm5, %ymm3, %ymm3
	addq	$8, %rax
	cmpq	%rdi, %rax
	jl	.Lphase1_loop

.Lphase2:
	# Phase 2: 4 elements, at most once (when (m & 4) != 0 past bound8)
	cmpq	%rsi, %rax		# if k >= bound4, skip
	jge	.Lreduce
	vmovupd	(%r8,%rax,8), %ymm4
	vmulpd	(%r9,%rax,8), %ymm4, %ymm4
	vaddpd	%ymm4, %ymm2, %ymm2
	addq	$4, %rax

.Lreduce:
	# Fold ymm2+ymm3 down to one scalar in the low double of xmm2.
	# (Zero when no vector phase ran, which is correct as +0.0.)
	vaddpd	%ymm3, %ymm2, %ymm2
	vextractf128 $1, %ymm2, %xmm3
	vaddpd	%xmm3, %xmm2, %xmm2
	vunpckhpd %xmm2, %xmm2, %xmm3
	vaddsd	%xmm3, %xmm2, %xmm2

.Ltail_loop:
	# Phase 3: scalar tail, m & 3 elements (also covers m < 4 entirely)
	cmpq	%r13, %rax		# if k >= m, done
	jge	.Lc_update
	vmovsd	(%r8,%rax,8), %xmm4
	vmulsd	(%r9,%rax,8), %xmm4, %xmm4
	vaddsd	%xmm4, %xmm2, %xmm2
	incq	%rax
	jmp	.Ltail_loop

.Lc_update:
	# C[i][j] = alpha*dot + beta*C[i][j], with j <= i always
	vmulsd	%xmm0, %xmm2, %xmm2	# alpha * dot
	vmovsd	(%r10,%rbp,8), %xmm4	# old C[i][j]
	vmulsd	%xmm1, %xmm4, %xmm4	# beta * C[i][j]
	vaddsd	%xmm4, %xmm2, %xmm2
	vmovsd	%xmm2, (%r10,%rbp,8)

	incq	%rbp			# j++
	addq	%r14, %r9		# r9 = &A[j][0]
	cmpq	%rbx, %rbp		# loop while j <= i
	jle	.Linner_loop

	incq	%rbx			# i++
	addq	%r14, %r8		# r8  = &A[i][0]
	addq	%r15, %r10		# r10 = &C[i][0]
	cmpq	%r12, %rbx		# loop while i < n
	jl	.Louter_loop

	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

	.size	syrk, .-syrk
	.section .note.GNU-stack,"",@progbits
