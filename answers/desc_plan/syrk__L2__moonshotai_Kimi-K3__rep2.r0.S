	.text
	.globl	syrk
	.type	syrk, @function

# void syrk(long n, long m, double alpha, double beta,
#           double *C, const double *A)
#
# System V AMD64 ABI:
#   %rdi = n        %rsi = m
#   %xmm0 = alpha   %xmm1 = beta
#   %rdx = C        %rcx = A
#
# Computes C = alpha*A*A^T + beta*C on the lower triangle of C (j <= i).
# C is row-major n x n, A is row-major n x m.
#
# Register use:
#   %rbx  = i                       %rbp  = j
#   %r12  = &A[i][0]                %r13  = &A[j][0]
#   %r14  = &C[i][0]                %r15  = i + 1 (inner loop bound)
#   %r8   = k byte offset           %r9   = 8 * (m & ~3)   (vector limit)
#   %r10  = 8 * m (A row stride / scalar limit)
#   %r11  = 8 * n (C row stride)
#   %ymm9 = vector accumulator      %xmm10 = remainder accumulator
#   %ymm8/%xmm11/%xmm12 = scratch
#   %xmm0/%xmm1 hold alpha/beta for the whole function (only ymm/xmm 8-15
#   are touched by the dot product).

syrk:
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	leaq	(,%rsi,8), %r10		# r10 = 8*m  (A row stride, scalar k limit)
	leaq	(,%rdi,8), %r11		# r11 = 8*n  (C row stride)
	movq	%rsi, %rax
	andq	$-4, %rax		# rax = m & ~3
	leaq	(,%rax,8), %r9		# r9  = 8*(m & ~3)  (vector k limit)

	movq	%rcx, %r12		# &A[0][0]
	movq	%rdx, %r14		# &C[0][0]
	xorl	%ebx, %ebx		# i = 0

.Louter:
	cmpq	%rdi, %rbx
	jge	.Ldone
	leaq	1(%rbx), %r15		# r15 = i+1 : j runs 0..i inclusive
	movq	%rcx, %r13		# &A[j=0][0]
	xorl	%ebp, %ebp		# j = 0

.Linner:
	# ---- dot product of A row i (r12) and A row j (r13), length m ----
	vxorpd	%xmm9, %xmm9, %xmm9	# zero whole ymm9
	vxorpd	%xmm10, %xmm10, %xmm10
	xorl	%r8d, %r8d		# k byte offset = 0

.Lkvec:					# 4 doubles per iteration
	cmpq	%r9, %r8
	jge	.Lkrem
	vmovupd	(%r12,%r8), %ymm8
	vmulpd	(%r13,%r8), %ymm8, %ymm8
	vaddpd	%ymm8, %ymm9, %ymm9
	addq	$32, %r8
	jmp	.Lkvec

.Lkrem:					# m & 3 leftover doubles (0-3 iterations)
	cmpq	%r10, %r8
	jge	.Lkreduce
	vmovsd	(%r12,%r8), %xmm11
	vmulsd	(%r13,%r8), %xmm11, %xmm11
	vaddsd	%xmm11, %xmm10, %xmm10
	addq	$8, %r8
	jmp	.Lkrem

.Lkreduce:
					# horizontal sum of ymm9 into low xmm9
	vextractf128	$1, %ymm9, %xmm12
	vaddpd	%xmm12, %xmm9, %xmm9
	vunpckhpd	%xmm9, %xmm9, %xmm12
	vaddsd	%xmm12, %xmm9, %xmm9
	vaddsd	%xmm10, %xmm9, %xmm9	# fold in remainder elements

	# ---- C[i][j] = alpha*dot + beta*C[i][j] ----
	vmulsd	%xmm0, %xmm9, %xmm9	# alpha * dot
	vmovsd	(%r14,%rbp,8), %xmm11	# C[i][j]
	vmulsd	%xmm1, %xmm11, %xmm11	# beta * C[i][j]
	vaddsd	%xmm11, %xmm9, %xmm9
	vmovsd	%xmm9, (%r14,%rbp,8)	# store C[i][j]

	incq	%rbp			# j++
	addq	%r10, %r13		# next A row j
	cmpq	%r15, %rbp
	jl	.Linner

	incq	%rbx			# i++
	addq	%r10, %r12		# next A row i
	addq	%r11, %r14		# next C row i
	jmp	.Louter

.Ldone:
	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret

	.size	syrk, .-syrk
	.section	.note.GNU-stack,"",@progbits
