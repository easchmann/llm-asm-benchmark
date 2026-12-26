/* trmm: B = alpha * A^T * B
 *   A: m x m unit lower triangular (only strictly lower part read), row-major
 *   B: m x n, row-major, overwritten with the result
 *
 * Arguments (System V):
 *   rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B
 *
 * Row i of the result is  alpha * (B[i][:] + sum_{k=i+1}^{m-1} A[k][i]*B[k][:]).
 * Rows are processed in increasing i, so rows k > i read by the update have not
 * been overwritten yet and the computation can be done in place.
 *
 * Register use:
 *   r9  = i,  r8 = &B[i][0]
 *   r11 = k, r10 = &B[k][0], rax = &A[k][i] (advances by 8*m per k)
 *   rbx = j, r12 = n & -4 (vector loop bound)
 *   ymm0 = alpha broadcast (xmm0 low lane = alpha), ymm2 = A[k][i] broadcast,
 *   ymm3/ymm4 = temporaries
 */
	.text
	.globl	trmm
	.type	trmm, @function
trmm:
	pushq	%rbx
	pushq	%r12

	vbroadcastsd	%xmm0, %ymm0		# ymm0 = alpha in all 4 lanes

	movq	%rsi, %r12
	andq	$-4, %r12			# r12 = n rounded down to a multiple of 4

	xorl	%r9d, %r9d			# i = 0
	movq	%rcx, %r8			# r8 = &B[0][0]

.Lrow:
	cmpq	%rdi, %r9
	jge	.Ldone

	/* ---- accumulate: B[i][:] += A[k][i] * B[k][:] for k = i+1 .. m-1 ---- */
	leaq	1(%r9), %r11			# k = i+1
	movq	%r11, %rax
	imulq	%rdi, %rax			# k*m
	addq	%r9, %rax			# k*m + i
	leaq	(%rdx,%rax,8), %rax		# rax = &A[k][i]
	leaq	(%r8,%rsi,8), %r10		# r10 = &B[k][0]

.Lkloop:
	cmpq	%rdi, %r11
	jge	.Lscale

	vbroadcastsd	(%rax), %ymm2		# ymm2 = A[k][i]

	xorl	%ebx, %ebx			# j = 0
.Lkvec:
	cmpq	%r12, %rbx
	jge	.Lkscalar
	vmovupd	(%r8,%rbx,8), %ymm4		# B[i][j..j+3]
	vmulpd	(%r10,%rbx,8), %ymm2, %ymm3	# A[k][i] * B[k][j..j+3]
	vaddpd	%ymm3, %ymm4, %ymm4
	vmovupd	%ymm4, (%r8,%rbx,8)
	addq	$4, %rbx
	jmp	.Lkvec
.Lkscalar:
	cmpq	%rsi, %rbx
	jge	.Lknext
	vmovsd	(%r8,%rbx,8), %xmm4		# B[i][j]
	vmulsd	(%r10,%rbx,8), %xmm2, %xmm3	# A[k][i] * B[k][j]
	vaddsd	%xmm3, %xmm4, %xmm4
	vmovsd	%xmm4, (%r8,%rbx,8)
	incq	%rbx
	jmp	.Lkscalar
.Lknext:
	incq	%r11
	leaq	(%rax,%rdi,8), %rax		# &A[k][i] += m elements
	leaq	(%r10,%rsi,8), %r10		# &B[k][0] += n elements
	jmp	.Lkloop

	/* ---- scale row i by alpha ---- */
.Lscale:
	xorl	%ebx, %ebx			# j = 0
.Lsvec:
	cmpq	%r12, %rbx
	jge	.Lsscalar
	vmovupd	(%r8,%rbx,8), %ymm3
	vmulpd	%ymm0, %ymm3, %ymm3
	vmovupd	%ymm3, (%r8,%rbx,8)
	addq	$4, %rbx
	jmp	.Lsvec
.Lsscalar:
	cmpq	%rsi, %rbx
	jge	.Lnextrow
	vmulsd	(%r8,%rbx,8), %xmm0, %xmm3	# alpha * B[i][j]
	vmovsd	%xmm3, (%r8,%rbx,8)
	incq	%rbx
	jmp	.Lsscalar
.Lnextrow:
	incq	%r9
	leaq	(%r8,%rsi,8), %r8		# advance to next row of B
	jmp	.Lrow

.Ldone:
	popq	%r12
	popq	%rbx
	vzeroupper
	ret
	.size	trmm, .-trmm

	.section	.note.GNU-stack,"",@progbits
