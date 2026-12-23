/*
 * void trmm(long m, long n, double alpha, const double *A, double *B);
 *
 * A : m x m, row-major, unit lower triangular (diagonal is 1, only k > i used)
 * B : m x n, row-major, overwritten in place with
 *
 *     B[i][j] = alpha * ( B[i][j] + sum_{k = i+1 .. m-1} A[k][i] * B[k][j] )
 *
 * System V AMD64: rdi=m, rsi=n, xmm0=alpha, rdx=A, rcx=B
 *
 * Register use
 *   xmm0/ymm0 : alpha (scalar in xmm0, broadcast in ymm0)
 *   ymm2      : broadcast of A[k][i];  ymm3/ymm4 : temporaries
 *   rax       : 8*m  (column stride of A)
 *   rsi       : 8*n  (row stride of B = length of one B row in bytes)
 *   r12       : 8*(n & -4)  bytes covered by vector (AVX) touches
 *   rbx       : byte offset of column j inside the current row
 *   r8        : &B[i][0]
 *   r10       : &B[k][0]
 *   r11       : &A[k][i]
 *   rdx       : &A[i+1][i]  (start of the used part of column i)
 *   rdi       : pointer just past the end of B
 *
 * Rows are processed in increasing i, so rows k > i are still untouched
 * when row i is accumulated; the accumulation is done in place and the row
 * is scaled by alpha afterwards.
 */

	.text
	.globl	trmm
	.type	trmm, @function
	.p2align 4
trmm:
	pushq	%rbx
	pushq	%r12

	# alpha -> all lanes of ymm0 (xmm0 still holds alpha afterwards)
	vbroadcastsd	%xmm0, %ymm0

	movq	%rdi, %rax
	salq	$3, %rax			# rax = 8*m : A column stride
	salq	$3, %rsi			# rsi = 8*n : B row stride
	imulq	%rsi, %rdi			# rdi = 8*m*n
	leaq	(%rcx,%rdi), %rdi		# rdi = end of B
	movq	%rsi, %r12
	andq	$-32, %r12			# r12 = 8*(n & -4)
	leaq	(%rdx,%rax), %rdx		# rdx = &A[1][0]
	movq	%rcx, %r8			# r8  = &B[0][0]

	# ---------- i loop : build and scale row i ----------
.L_i_loop:
	cmpq	%rdi, %r8			# i < m ?
	jae	.L_done

	leaq	(%r8,%rsi), %r10		# r10 = &B[i+1][0]
	movq	%rdx, %r11			# r11 = &A[i+1][i]

	# ---------- k loop : B[i] += A[k][i] * B[k] ----------
.L_k_loop:
	cmpq	%rdi, %r10			# k < m ?
	jae	.L_scale

	vbroadcastsd	(%r11), %ymm2		# ymm2 = A[k][i]
	xorl	%ebx, %ebx

.L_j_vec:
	cmpq	%rbx, %r12			# while (j < n & -4) ...
	jbe	.L_j_vec_done
	vmovupd	(%r8,%rbx), %ymm3		# B[i][j..j+3]
	vmovupd	(%r10,%rbx), %ymm4		# B[k][j..j+3]
	vmulpd	%ymm2, %ymm4, %ymm4
	vaddpd	%ymm4, %ymm3, %ymm3
	vmovupd	%ymm3, (%r8,%rbx)
	addq	$32, %rbx
	jmp	.L_j_vec
.L_j_vec_done:

	vmovsd	(%r11), %xmm2			# scalar A[k][i]

.L_j_sca:
	cmpq	%rbx, %rsi			# while (offset < 8*n) ...
	jbe	.L_j_sca_done
	vmovsd	(%r8,%rbx), %xmm3
	vmovsd	(%r10,%rbx), %xmm4
	vmulsd	%xmm2, %xmm4, %xmm4
	vaddsd	%xmm4, %xmm3, %xmm3
	vmovsd	%xmm3, (%r8,%rbx)
	addq	$8, %rbx
	jmp	.L_j_sca
.L_j_sca_done:

	addq	%rsi, %r10			# next row of B
	addq	%rax, %r11			# next row of A
	jmp	.L_k_loop

	# ---------- scale row i by alpha ----------
.L_scale:
	xorl	%ebx, %ebx

.L_scale_vec:
	cmpq	%rbx, %r12
	jbe	.L_scale_vec_done
	vmovupd	(%r8,%rbx), %ymm3
	vmulpd	%ymm0, %ymm3, %ymm3
	vmovupd	%ymm3, (%r8,%rbx)
	addq	$32, %rbx
	jmp	.L_scale_vec
.L_scale_vec_done:

.L_scale_sca:
	cmpq	%rbx, %rsi
	jbe	.L_next_row
	vmovsd	(%r8,%rbx), %xmm3
	vmulsd	%xmm0, %xmm3, %xmm3		# xmm0 low lane = alpha
	vmovsd	%xmm3, (%r8,%rbx)
	addq	$8, %rbx
	jmp	.L_scale_sca

.L_next_row:
	addq	%rsi, %r8			# r8  = &B[i+1][0]
	leaq	8(%rdx,%rax), %rdx		# rdx = &A[i+2][i+1]
	jmp	.L_i_loop

.L_done:
	vzeroupper
	popq	%r12
	popq	%rbx
	ret
	.size	trmm, .-trmm

	.section	.note.GNU-stack,"",@progbits
