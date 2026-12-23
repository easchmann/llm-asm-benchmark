/*
 * void combo_matvec(double *out, const double *Q, double b2, long n,
 *                   double *work, const double *P, double a1,
 *                   const double *xv);
 *
 * Computes  out = a1 * (P * xv) + b2 * (Q * xv)
 *
 * out, work, xv contain n elements; P and Q are n x n, column-major
 * (element (i, j) of a matrix M is stored at M[j*n + i]).
 *
 * System V AMD64 parameter map:
 *   %rdi = out    %rsi = Q   %xmm0 = b2   %rdx = n
 *   %rcx = work   %r8  = P   %xmm1 = a1   %r9  = xv
 *
 * Plan:
 *   1. zero out[] and work[]
 *   2. work[i] = sum_j Q[i,j]*xv[j]        (accumulate over columns of Q)
 *   3. out[i]  = sum_j P[i,j]*xv[j]        (accumulate over columns of P)
 *   4. out[i]  = a1*out[i] + b2*work[i]
 *
 * Columns are contiguous in memory, so the inner loop walks rows, is
 * unaligned-load/store friendly, and uses 256-bit vector operations on
 * 4 doubles at a time (only AVX/SSE-style instructions are used).
 */

	.text
	.p2align 4
	.globl	combo_matvec
	.type	combo_matvec, @function
combo_matvec:
	testq	%rdx, %rdx
	jle	.Lexit

	/* ---------- 1. zero out[] and work[] ---------- */
	vxorpd	%ymm4, %ymm4, %ymm4
	xorl	%r10d, %r10d
	movq	%rdx, %rax
.Lz_loop:
	cmpq	$4, %rax
	jl	.Lz_tail
	vmovupd	%ymm4, (%rdi, %r10, 8)
	vmovupd	%ymm4, (%rcx, %r10, 8)
	addq	$4, %r10
	subq	$4, %rax
	jmp	.Lz_loop
.Lz_tail:
	testq	%rax, %rax
	jz	.Lz_done
	vmovsd	%xmm4, (%rdi, %r10, 8)
	vmovsd	%xmm4, (%rcx, %r10, 8)
	incq	%r10
	decq	%rax
	jnz	.Lz_tail
.Lz_done:

	/* ---------- 2. work[] = Q * xv ---------- */
	/* %rsi walks the columns of Q, %rcx is work[] */
	xorl	%r11d, %r11d		/* j = 0 */
.La_col:
	vbroadcastsd	(%r9, %r11, 8), %ymm5	/* ymm5 = xv[j] */

	xorl	%r10d, %r10d		/* i = 0 */
	movq	%rdx, %rax
	andq	$3, %rax		/* n & 3, handled first */
	testq	%rax, %rax
	jz	.La_vec
.La_tail:
	vmovsd	(%rsi, %r10, 8), %xmm2
	vmovsd	(%rcx, %r10, 8), %xmm3
	vmulsd	%xmm5, %xmm2, %xmm2
	vaddsd	%xmm2, %xmm3, %xmm3
	vmovsd	%xmm3, (%rcx, %r10, 8)
	incq	%r10
	decq	%rax
	jnz	.La_tail
.La_vec:
	movq	%rdx, %rax
	subq	%r10, %rax
	shrq	$2, %rax		/* number of 4-row blocks */
	jz	.La_next
.La_vec_loop:
	vmovupd	(%rsi, %r10, 8), %ymm2
	vmovupd	(%rcx, %r10, 8), %ymm3
	vmulpd	%ymm5, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm3, %ymm3
	vmovupd	%ymm3, (%rcx, %r10, 8)
	addq	$4, %r10
	decq	%rax
	jnz	.La_vec_loop
.La_next:
	leaq	(,%rdx, 8), %rax
	addq	%rax, %rsi		/* next column of Q */
	incq	%r11
	cmpq	%rdx, %r11
	jl	.La_col

	/* ---------- 3. out[] = P * xv ---------- */
	/* %r8 walks the columns of P, %rdi is out[] */
	xorl	%r11d, %r11d		/* j = 0 */
.Lb_col:
	vbroadcastsd	(%r9, %r11, 8), %ymm5	/* ymm5 = xv[j] */

	xorl	%r10d, %r10d		/* i = 0 */
	movq	%rdx, %rax
	andq	$3, %rax
	testq	%rax, %rax
	jz	.Lb_vec
.Lb_tail:
	vmovsd	(%r8, %r10, 8), %xmm2
	vmovsd	(%rdi, %r10, 8), %xmm3
	vmulsd	%xmm5, %xmm2, %xmm2
	vaddsd	%xmm2, %xmm3, %xmm3
	vmovsd	%xmm3, (%rdi, %r10, 8)
	incq	%r10
	decq	%rax
	jnz	.Lb_tail
.Lb_vec:
	movq	%rdx, %rax
	subq	%r10, %rax
	shrq	$2, %rax
	jz	.Lb_next
.Lb_vec_loop:
	vmovupd	(%r8, %r10, 8), %ymm2
	vmovupd	(%rdi, %r10, 8), %ymm3
	vmulpd	%ymm5, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm3, %ymm3
	vmovupd	%ymm3, (%rdi, %r10, 8)
	addq	$4, %r10
	decq	%rax
	jnz	.Lb_vec_loop
.Lb_next:
	leaq	(,%rdx, 8), %rax
	addq	%rax, %r8		/* next column of P */
	incq	%r11
	cmpq	%rdx, %r11
	jl	.Lb_col

	/* ---------- 4. out[i] = a1*out[i] + b2*work[i] ---------- */
	vmovddup	%xmm1, %xmm4
	vinsertf128	$1, %xmm4, %ymm4, %ymm4	/* ymm4 = a1 */
	vmovddup	%xmm0, %xmm5
	vinsertf128	$1, %xmm5, %ymm5, %ymm5	/* ymm5 = b2 */

	xorl	%r10d, %r10d
	movq	%rdx, %rax
	andq	$3, %rax
	testq	%rax, %rax
	jz	.Lc_vec
.Lc_tail:
	vmovsd	(%rdi, %r10, 8), %xmm2
	vmovsd	(%rcx, %r10, 8), %xmm3
	vmulsd	%xmm4, %xmm2, %xmm2
	vmulsd	%xmm5, %xmm3, %xmm3
	vaddsd	%xmm3, %xmm2, %xmm2
	vmovsd	%xmm2, (%rdi, %r10, 8)
	incq	%r10
	decq	%rax
	jnz	.Lc_tail
.Lc_vec:
	movq	%rdx, %rax
	subq	%r10, %rax
	shrq	$2, %rax
	jz	.Lc_done
.Lc_vec_loop:
	vmovupd	(%rdi, %r10, 8), %ymm2
	vmovupd	(%rcx, %r10, 8), %ymm3
	vmulpd	%ymm4, %ymm2, %ymm2
	vmulpd	%ymm5, %ymm3, %ymm3
	vaddpd	%ymm3, %ymm2, %ymm2
	vmovupd	%ymm2, (%rdi, %r10, 8)
	addq	$4, %r10
	decq	%rax
	jnz	.Lc_vec_loop
.Lc_done:
	vzeroupper
.Lexit:
	ret
	.size	combo_matvec, .-combo_matvec

	.section	.note.GNU-stack,"",@progbits
