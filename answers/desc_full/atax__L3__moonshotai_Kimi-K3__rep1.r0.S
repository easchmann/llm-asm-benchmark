	.text
	.globl	atax
	.type	atax, @function

# void atax(long m, long n, const double *A, const double *x,
#           double *y, double *tmp)
# rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp
#
# Computes tmp = A*x, then y = A^T*tmp.
# Uses 256-bit AVX (4 doubles per op) with scalar tail handling.

atax:
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14

	movq	%rsi, %r14
	andq	$-4, %r14		# r14 = n rounded down to multiple of 4

	# -------------------------------------------------------
	# Phase 1: tmp[i] = sum_j A[i*n+j] * x[j]
	# -------------------------------------------------------
	movq	%rdx, %r12		# r12 = current row: &A[i*n]
	xorl	%ebx, %ebx		# i = 0
.Lp1_i:
	cmpq	%rdi, %rbx
	jge	.Lp1_done
	vxorpd	%ymm0, %ymm0, %ymm0	# vector accumulator
	xorl	%r13d, %r13d		# j = 0
.Lp1_j4:
	cmpq	%r14, %r13
	jge	.Lp1_tail
	vmovupd	(%r12,%r13,8), %ymm1	# A[i*n+j .. +3]
	vmulpd	(%rcx,%r13,8), %ymm1, %ymm1	# * x[j .. j+3]
	vaddpd	%ymm1, %ymm0, %ymm0
	addq	$4, %r13
	jmp	.Lp1_j4
.Lp1_tail:
	# reduce ymm0 to scalar in xmm0
	vextractf128	$1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0
	vunpckhpd	%xmm0, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
.Lp1_j1:
	cmpq	%rsi, %r13
	jge	.Lp1_store
	vmovsd	(%r12,%r13,8), %xmm1
	vmulsd	(%rcx,%r13,8), %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	incq	%r13
	jmp	.Lp1_j1
.Lp1_store:
	vmovsd	%xmm0, (%r9,%rbx,8)	# tmp[i] = dot product
	leaq	(%r12,%rsi,8), %r12	# advance row pointer by n doubles
	incq	%rbx
	jmp	.Lp1_i
.Lp1_done:

	# -------------------------------------------------------
	# Phase 2a: y[j] = 0 for j in [0, n)
	# -------------------------------------------------------
	vxorpd	%ymm0, %ymm0, %ymm0
	xorl	%r13d, %r13d
.Lz_j4:
	cmpq	%r14, %r13
	jge	.Lz_j1
	vmovupd	%ymm0, (%r8,%r13,8)
	addq	$4, %r13
	jmp	.Lz_j4
.Lz_j1:
	cmpq	%rsi, %r13
	jge	.Lz_done
	vmovsd	%xmm0, (%r8,%r13,8)
	incq	%r13
	jmp	.Lz_j1
.Lz_done:

	# -------------------------------------------------------
	# Phase 2b: y[j] += A[i*n+j] * tmp[i] for all i, j
	# -------------------------------------------------------
	movq	%rdx, %r12		# reset row pointer to A
	xorl	%ebx, %ebx		# i = 0
.Lp2_i:
	cmpq	%rdi, %rbx
	jge	.Lp2_done
	vbroadcastsd	(%r9,%rbx,8), %ymm1	# ymm1 = tmp[i] in all lanes
	xorl	%r13d, %r13d		# j = 0
.Lp2_j4:
	cmpq	%r14, %r13
	jge	.Lp2_j1
	vmovupd	(%r12,%r13,8), %ymm2	# A[i*n+j .. +3]
	vmulpd	%ymm1, %ymm2, %ymm2	# * tmp[i]
	vaddpd	(%r8,%r13,8), %ymm2, %ymm2	# += y[j .. j+3]
	vmovupd	%ymm2, (%r8,%r13,8)
	addq	$4, %r13
	jmp	.Lp2_j4
.Lp2_j1:
	cmpq	%rsi, %r13
	jge	.Lp2_next
	vmovsd	(%r12,%r13,8), %xmm2
	vmulsd	%xmm1, %xmm2, %xmm2
	vaddsd	(%r8,%r13,8), %xmm2, %xmm2
	vmovsd	%xmm2, (%r8,%r13,8)
	incq	%r13
	jmp	.Lp2_j1
.Lp2_next:
	leaq	(%r12,%rsi,8), %r12	# advance row pointer by n doubles
	incq	%rbx
	jmp	.Lp2_i
.Lp2_done:

	vzeroupper			# avoid AVX/SSE transition penalty
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret
	.size	atax, .-atax
