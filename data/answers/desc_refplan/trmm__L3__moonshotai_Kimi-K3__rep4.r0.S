	.text
	.globl	trmm
	.type	trmm, @function

/* void trmm(long m, long n, double alpha, const double *A, double *B)
 *
 * B := alpha * A^T * B, A unit lower triangular (diagonal taken as 1,
 * entries on/above the diagonal never read).
 * Result row i = alpha * (B[i][*] + sum_{k=i+1}^{m-1} A[k][i] * B[k][*]).
 * Rows are processed in increasing i, so every row k that is read has
 * not been overwritten yet: the computation can be done in place.
 *
 * Arguments (System V): rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B.
 *
 * Register use:
 *   rbx  = column index j			(callee-saved)
 *   r12  = n & -4 (vector bound)		(callee-saved)
 *   r13  = 8*n   (B row stride, bytes)	(callee-saved)
 *   r14  = 8*m   (A row stride, bytes)	(callee-saved)
 *   r9   = row index i
 *   r8   = pointer to B row i
 *   r11  = k
 *   r10  = pointer to B row k
 *   rax  = pointer to A[k][i]
 *   ymm0 = alpha broadcast (low lane of xmm0 stays alpha)
 *   ymm2 = broadcast of A[k][i]
 *   ymm3, ymm4 = temporaries
 */
trmm:
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14

	vbroadcastsd	%xmm0, %ymm0		# ymm0 = {alpha, alpha, alpha, alpha}

	movq	%rsi, %r12
	andq	$-4, %r12			# r12 = n & -4
	leaq	(,%rsi,8), %r13			# r13 = 8*n
	leaq	(,%rdi,8), %r14			# r14 = 8*m

	xorl	%r9d, %r9d			# i = 0
	movq	%rcx, %r8			# r8 = &B[0][0]

.Li_loop:
	cmpq	%rdi, %r9
	jge	.Ldone

	# Set up k = i+1 pointers: &A[k][i] and &B[k][0]
	leaq	1(%r9), %r11			# k = i+1
	movq	%r11, %rax
	imulq	%rdi, %rax			# (i+1)*m
	addq	%r9, %rax			# (i+1)*m + i
	leaq	(%rdx,%rax,8), %rax		# rax = &A[k][i]
	leaq	(%r8,%r13), %r10		# r10 = &B[k][0]

.Lk_test:
	cmpq	%rdi, %r11
	jge	.Lscale				# no more k: go scale row i

	vbroadcastsd	(%rax), %ymm2		# ymm2 = {A[k][i], ...}

	xorl	%ebx, %ebx			# j = 0
.Lk_vec:					# B[i][j] += A[k][i] * B[k][j], 4 at a time
	cmpq	%r12, %rbx
	jge	.Lk_scal
	vmovupd	(%r10,%rbx,8), %ymm3		# B[k][j..j+3]
	vmovupd	(%r8,%rbx,8), %ymm4		# B[i][j..j+3]
	vmulpd	%ymm2, %ymm3, %ymm3
	vaddpd	%ymm4, %ymm3, %ymm3
	vmovupd	%ymm3, (%r8,%rbx,8)
	addq	$4, %rbx
	jmp	.Lk_vec

.Lk_scal:					# scalar tail, j < n
	cmpq	%rsi, %rbx
	jge	.Lk_next
	vmovsd	(%r8,%rbx,8), %xmm4
	vmovsd	(%r10,%rbx,8), %xmm3
	vmulsd	%xmm2, %xmm3, %xmm3		# low lane of xmm2 = A[k][i]
	vaddsd	%xmm4, %xmm3, %xmm3
	vmovsd	%xmm3, (%r8,%rbx,8)
	incq	%rbx
	jmp	.Lk_scal

.Lk_next:
	addq	%r14, %rax			# advance to &A[k+1][i]
	addq	%r13, %r10			# advance to &B[k+1][0]
	incq	%r11
	jmp	.Lk_test

.Lscale:					# row i *= alpha
	xorl	%ebx, %ebx			# j = 0
.Ls_vec:
	cmpq	%r12, %rbx
	jge	.Ls_scal
	vmovupd	(%r8,%rbx,8), %ymm3
	vmulpd	%ymm0, %ymm3, %ymm3
	vmovupd	%ymm3, (%r8,%rbx,8)
	addq	$4, %rbx
	jmp	.Ls_vec

.Ls_scal:
	cmpq	%rsi, %rbx
	jge	.Ls_done
	vmovsd	(%r8,%rbx,8), %xmm3
	vmulsd	%xmm0, %xmm3, %xmm3
	vmovsd	%xmm3, (%r8,%rbx,8)
	incq	%rbx
	jmp	.Ls_scal

.Ls_done:
	addq	%r13, %r8			# advance to B row i+1
	incq	%r9
	jmp	.Li_loop

.Ldone:
	vzeroupper
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret
	.size	trmm, .-trmm
