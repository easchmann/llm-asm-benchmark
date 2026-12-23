	.text
	.globl	syrk
	.type	syrk, @function

# ---------------------------------------------------------------------------
# void syrk(long n, long m, double alpha, double beta,
#           double *C, const double *A);
#
# SysV AMD64 ABI:
#   rdi = n, rsi = m, xmm0 = alpha, xmm1 = beta, rdx = C, rcx = A
#
# C is n x n row-major, A is n x m row-major.
# For j <= i:
#        C[i][j] = alpha * sum_{k=0..m-1} A[i][k]*A[j][k] + beta*C[i][j]
# For j  > i:
#        C[i][j] is left untouched.
#
# Register use:
#   rdi = n                     rsi = m
#   rdx = C base                rcx = A base
#   r10 = 8*n (C row stride)    r11 = 8*m (A row stride)
#   r8  = i  (row index)        r9  = &C[i][0]
#   r12 = &A[i][0]              r13 = &A[j][0]
#   rbx = &C[i][j]  (walks along row i)
#   r14, r15 = walking pointers inside the dot product
#   xmm10 = alpha               xmm11 = beta
# ---------------------------------------------------------------------------

syrk:
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	vmovapd	%xmm0, %xmm10			# xmm10 = alpha
	vmovapd	%xmm1, %xmm11			# xmm11 = beta

	movq	%rdi, %r10
	salq	$3, %r10			# r10 = 8*n  = C row stride
	movq	%rsi, %r11
	salq	$3, %r11			# r11 = 8*m  = A row stride

	# ------------------------------------------------------------------
	# Phase 1:  C = beta * C , lower triangle only (j <= i).
	# The lower triangle of row i is the contiguous prefix 0..i of that
	# row, so this is a simple row-wise scaled store of i+1 elements.
	# ------------------------------------------------------------------
	testq	%rdi, %rdi
	jz	.Ldone

	vbroadcastsd	%xmm11, %ymm2		# [beta, beta, beta, beta]
	xorl	%r8d, %r8d			# i = 0
	movq	%rdx, %r9			# &C[0][0]

.Lscale_row:
	leaq	1(%r8), %rax			# rax = i+1 elements
	movq	%r9, %rbx
	cmpq	$4, %rax
	jb	.Lscale_tail

.Lscale_vec:
	vmovupd	(%rbx), %ymm3
	vmulpd	%ymm2, %ymm3, %ymm3
	vmovupd	%ymm3, (%rbx)
	addq	$32, %rbx
	subq	$4, %rax
	cmpq	$4, %rax
	jae	.Lscale_vec

.Lscale_tail:
	cmpq	$2, %rax
	jb	.Lscale_tail1
	vmovupd	(%rbx), %xmm3
	vmulpd	%xmm2, %xmm3, %xmm3
	vmovupd	%xmm3, (%rbx)
	addq	$16, %rbx
	subq	$2, %rax

.Lscale_tail1:
	testq	%rax, %rax
	jz	.Lscale_next
	vmovsd	(%rbx), %xmm3
	vmulsd	%xmm11, %xmm3, %xmm3
	vmovsd	%xmm3, (%rbx)

.Lscale_next:
	addq	%r10, %r9			# next row of C
	incq	%r8
	cmpq	%rdi, %r8
	jb	.Lscale_row

	# ------------------------------------------------------------------
	# Phase 2:  C[i][j] += alpha * dot(A[i], A[j])   for j = 0 .. i
	#
	# Termination of the inner j loop is done by comparing the walking
	# A row pointer with &A[i][0] (row j == row i is the last one).
	# ------------------------------------------------------------------
	xorl	%r8d, %r8d			# i = 0
	movq	%rdx, %r9			# &C[i][0]
	movq	%rcx, %r12			# &A[i][0]

.Li_loop:
	movq	%r9, %rbx			# &C[i][j]
	movq	%rcx, %r13			# &A[0][0]

.Lj_loop:
	# ------------------------- dot(A[i], A[j], m) ---------------------
	vxorpd	%ymm4, %ymm4, %ymm4
	vxorpd	%ymm5, %ymm5, %ymm5
	vxorpd	%ymm6, %ymm6, %ymm6
	vxorpd	%ymm7, %ymm7, %ymm7
	vxorpd	%ymm8, %ymm8, %ymm8
	vxorpd	%ymm9, %ymm9, %ymm9

	movq	%rsi, %rax			# remaining elements
	movq	%r12, %r14			# p = &A[i][0]
	movq	%r13, %r15			# q = &A[j][0]

	cmpq	$16, %rax
	jb	.Ldot_tail4

.Ldot_vec:					# 16 doubles / iteration
	vmovupd	(%r14), %ymm0
	vmovupd	(%r15), %ymm1
	vmulpd	%ymm1, %ymm0, %ymm0
	vaddpd	%ymm0, %ymm4, %ymm4

	vmovupd	32(%r14), %ymm0
	vmovupd	32(%r15), %ymm1
	vmulpd	%ymm1, %ymm0, %ymm0
	vaddpd	%ymm0, %ymm5, %ymm5

	vmovupd	64(%r14), %ymm0
	vmovupd	64(%r15), %ymm1
	vmulpd	%ymm1, %ymm0, %ymm0
	vaddpd	%ymm0, %ymm6, %ymm6

	vmovupd	96(%r14), %ymm0
	vmovupd	96(%r15), %ymm1
	vmulpd	%ymm1, %ymm0, %ymm0
	vaddpd	%ymm0, %ymm7, %ymm7

	addq	$128, %r14
	addq	$128, %r15
	subq	$16, %rax
	cmpq	$16, %rax
	jae	.Ldot_vec

.Ldot_tail4:					# chunks of 4
	cmpq	$4, %rax
	jb	.Ldot_tail2
	vmovupd	(%r14), %ymm0
	vmovupd	(%r15), %ymm1
	vmulpd	%ymm1, %ymm0, %ymm0
	vaddpd	%ymm0, %ymm4, %ymm4
	addq	$32, %r14
	addq	$32, %r15
	subq	$4, %rax
	jmp	.Ldot_tail4

.Ldot_tail2:					# chunk of 2
	cmpq	$2, %rax
	jb	.Ldot_tail1
	vmovupd	(%r14), %xmm0
	vmovupd	(%r15), %xmm1
	vmulpd	%xmm1, %xmm0, %xmm0
	vaddpd	%xmm0, %xmm8, %xmm8
	addq	$16, %r14
	addq	$16, %r15
	subq	$2, %rax

.Ldot_tail1:					# last element
	testq	%rax, %rax
	jz	.Ldot_sum
	vmovsd	(%r14), %xmm0
	vmovsd	(%r15), %xmm1
	vmulsd	%xmm1, %xmm0, %xmm0
	vaddsd	%xmm0, %xmm9, %xmm9

.Ldot_sum:					# vertical + horizontal sum
	vaddpd	%ymm6, %ymm4, %ymm4
	vaddpd	%ymm7, %ymm5, %ymm5
	vaddpd	%ymm5, %ymm4, %ymm4		# 4 partials
	vextractf128	$1, %ymm4, %xmm5
	vaddpd	%xmm5, %xmm4, %xmm4		# 2 partials
	vunpckhpd	%xmm4, %xmm4, %xmm5
	vaddsd	%xmm5, %xmm4, %xmm3		# xmm3 = main sum

	vunpckhpd	%xmm8, %xmm8, %xmm5
	vaddsd	%xmm5, %xmm8, %xmm5		# sum of the 2-element tail
	vaddsd	%xmm5, %xmm3, %xmm3
	vaddsd	%xmm9, %xmm3, %xmm3		# plus the 1-element tail
	# ------------------------ end of dot ------------------------------

	vmulsd	%xmm10, %xmm3, %xmm3		# alpha * dot
	vaddsd	(%rbx), %xmm3, %xmm2		# + C[i][j]  (= beta*C[i][j])
	vmovsd	%xmm2, (%rbx)

	addq	$8, %rbx			# next column of C row i
	addq	%r11, %r13			# next row j of A
	cmpq	%r12, %r13			# stop after j == i
	jbe	.Lj_loop

	addq	%r10, %r9			# next row of C
	addq	%r11, %r12			# next row of A
	incq	%r8
	cmpq	%rdi, %r8
	jb	.Li_loop

.Ldone:
	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret

	.size	syrk, .-syrk

	.section .note.GNU-stack,"",@progbits
