/* void syrk(long n, long m, double alpha, double beta,
 *           double *C, const double *A)
 *
 * rdi = n, rsi = m, rdx = C, rcx = A, xmm0 = alpha, xmm1 = beta
 *
 * Computes C := alpha*A*A^T + beta*C, updating only the lower
 * triangle of C (row-major, both matrices).
 */
	.text
	.globl	syrk
	.type	syrk, @function
syrk:
	pushq	%rbx
	movq	%rsi, %rbx
	andq	$-4, %rbx		# rbx = m & -4: length of vector part

	movq	%rdx, %r9		# r9 = &C[i][0] (current row of C)
	movq	%rcx, %r8		# r8 = &A[i][0] (row i of A)
	xorl	%edx, %edx		# rdx = i (C pointer no longer needed)

.Li_loop:
	movq	%rcx, %r10		# r10 = &A[j][0], restart at row 0
	xorl	%r11d, %r11d		# r11 = j

.Lj_loop:
	# d = sum_{k<m} A[i][k] * A[j][k]   (rows r8 and r10)
	vxorpd	%ymm2, %ymm2, %ymm2	# 4-lane accumulator
	xorl	%eax, %eax		# rax = k

.Lvec_loop:
	cmpq	%rbx, %rax		# k < (m & -4) ?
	jae	.Lvec_done
	vmovupd	(%r8,%rax,8), %ymm3
	vmulpd	(%r10,%rax,8), %ymm3, %ymm3
	vaddpd	%ymm3, %ymm2, %ymm2
	addq	$4, %rax
	jmp	.Lvec_loop
.Lvec_done:
	# horizontal sum of ymm2 into xmm2
	vextractf128 $1, %ymm2, %xmm3
	vaddpd	%xmm3, %xmm2, %xmm2
	vunpckhpd %xmm2, %xmm2, %xmm3
	vaddsd	%xmm3, %xmm2, %xmm2

.Ltail_loop:				# scalar remainder, k < m
	cmpq	%rsi, %rax
	jae	.Ltail_done
	vmovsd	(%r8,%rax,8), %xmm3
	vmulsd	(%r10,%rax,8), %xmm3, %xmm3
	vaddsd	%xmm3, %xmm2, %xmm2
	incq	%rax
	jmp	.Ltail_loop
.Ltail_done:
	# C[i][j] = beta * C[i][j] + alpha * d
	vmulsd	(%r9,%r11,8), %xmm1, %xmm3
	vmulsd	%xmm2, %xmm0, %xmm2
	vaddsd	%xmm2, %xmm3, %xmm3
	vmovsd	%xmm3, (%r9,%r11,8)

	leaq	(%r10,%rsi,8), %r10	# advance to row j+1 of A
	incq	%r11
	cmpq	%rdx, %r11
	jbe	.Lj_loop		# loop while j <= i

	leaq	(%r9,%rdi,8), %r9	# advance to row i+1 of C
	leaq	(%r8,%rsi,8), %r8	# advance to row i+1 of A
	incq	%rdx
	cmpq	%rdi, %rdx
	jb	.Li_loop		# loop while i < n

	popq	%rbx
	vzeroupper
	ret
	.size	syrk, .-syrk
