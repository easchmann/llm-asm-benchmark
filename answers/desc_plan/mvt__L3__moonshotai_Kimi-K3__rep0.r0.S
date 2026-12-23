	.text
	.globl	mvt
	.type	mvt, @function

# void mvt(long n, double *x1, double *x2,
#          const double *y_1, const double *y_2, const double *A)
#
# System V AMD64 arguments:
#   rdi = n
#   rsi = x1
#   rdx = x2
#   rcx = y_1
#   r8  = y_2
#   r9  = A
#
# Phase 1: x1[i] += sum_j A[i*n+j] * y_1[j]        (dot products, vectorized over j)
# Phase 2: x2[i] += sum_j A[j*n+i] * y_2[j]        (reordered: outer j, inner i,
#                                                   each row is a contiguous AXPY on x2)
#
# No callee-saved registers are used; rsp is never adjusted.
# One quad of the leaf-function red zone, -8(%rsp), holds nv = n & -4.

mvt:
	# nv = n & -4 (element count covered by the 4-wide vector loops)
	movq	%rdi, %r10
	andq	$-4, %r10
	movq	%r10, -8(%rsp)

	# ---------------- Phase 1: x1 += A * y_1 ----------------
	xorl	%eax, %eax			# i = 0
.Lp1_outer:
	# r10 = &A[i*n] = r9 + 8*(i*n)
	movq	%rax, %r10
	imulq	%rdi, %r10
	leaq	(%r9,%r10,8), %r10

	vxorpd	%ymm0, %ymm0, %ymm0		# 4-lane accumulator = 0

	xorl	%r11d, %r11d			# j = 0
.Lp1_vec:
	cmpq	-8(%rsp), %r11			# while (j < nv)
	jge	.Lp1_vec_done
	vmovupd	(%r10,%r11,8), %ymm2		# A[i*n + j .. j+3]
	vmovupd	(%rcx,%r11,8), %ymm3		# y_1[j .. j+3]
	vmulpd	%ymm2, %ymm3, %ymm3
	vaddpd	%ymm3, %ymm0, %ymm0
	addq	$4, %r11
	jmp	.Lp1_vec
.Lp1_vec_done:
	# horizontal sum of ymm0 into low 64 bits of xmm0
	vextractf128	$1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0		# two partial sums
	vunpckhpd	%xmm0, %xmm0, %xmm1	# xmm1 low = high qword of xmm0
	vaddsd	%xmm1, %xmm0, %xmm0		# total in low 64 bits

.Lp1_tail:
	cmpq	%rdi, %r11			# while (j < n)
	jge	.Lp1_tail_done
	vmovsd	(%r10,%r11,8), %xmm2		# A[i*n + j]
	vmulsd	(%rcx,%r11,8), %xmm2, %xmm2	# * y_1[j]
	vaddsd	%xmm2, %xmm0, %xmm0
	incq	%r11
	jmp	.Lp1_tail
.Lp1_tail_done:
	# x1[i] += dot product
	vaddsd	(%rsi,%rax,8), %xmm0, %xmm0
	vmovsd	%xmm0, (%rsi,%rax,8)

	incq	%rax
	cmpq	%rdi, %rax			# while (i < n)
	jl	.Lp1_outer

	# ---------------- Phase 2: x2 += A^T * y_2 ----------------
	movq	-8(%rsp), %rcx			# rcx = nv (y_1 pointer dead now)

	xorl	%eax, %eax			# j = 0
.Lp2_outer:
	# r10 = &A[j*n] = r9 + 8*(j*n)
	movq	%rax, %r10
	imulq	%rdi, %r10
	leaq	(%r9,%r10,8), %r10

	vbroadcastsd	(%r8,%rax,8), %ymm1	# all lanes = y_2[j]

	xorl	%r11d, %r11d			# i = 0
.Lp2_vec:
	cmpq	%rcx, %r11			# while (i < nv)
	jge	.Lp2_vec_done
	vmovupd	(%r10,%r11,8), %ymm2		# A[j*n + i .. i+3]
	vmulpd	%ymm2, %ymm1, %ymm3		# * y_2[j]
	vaddpd	(%rdx,%r11,8), %ymm3, %ymm4	# + x2[i .. i+3]
	vmovupd	%ymm4, (%rdx,%r11,8)		# store x2
	addq	$4, %r11
	jmp	.Lp2_vec
.Lp2_vec_done:
.Lp2_tail:
	cmpq	%rdi, %r11			# while (i < n)
	jge	.Lp2_tail_done
	vmovsd	(%r10,%r11,8), %xmm2		# A[j*n + i]
	vmulsd	%xmm1, %xmm2, %xmm2		# * y_2[j] (low lane of xmm1)
	vaddsd	(%rdx,%r11,8), %xmm2, %xmm4	# + x2[i]
	vmovsd	%xmm4, (%rdx,%r11,8)
	incq	%r11
	jmp	.Lp2_tail
.Lp2_tail_done:
	incq	%rax
	cmpq	%rdi, %rax			# while (j < n)
	jl	.Lp2_outer

	vzeroupper
	ret

	.size	mvt, .-mvt
	.section .note.GNU-stack,"",@progbits
