/*
 * long lu(long n, double *A, long *ipiv);
 *
 * In-place LU factorization with partial pivoting.
 *
 *   A    : n x n matrix, row major (element (i,j) is A[i*n+j]),
 *          overwritten with the factors L and U.
 *   ipiv : array of n longs, filled with the pivot indices.
 *   return: 0 if no exactly-zero pivot was found,
 *           k+1 for the first step k whose pivot A[p][k] was exactly zero.
 *
 * System V AMD64 ABI:  rdi = n,  rsi = A,  rdx = ipiv,  result in rax.
 * Uses SSE2 / AVX (256-bit) instructions only, no calls, no FMA.
 *
 * Registers kept throughout the outer loop:
 *   r12 = n, r13 = A, r14 = ipiv, r15 = k, r8 = 8*n (row stride in bytes),
 *   rbp = info, xmm7 = abs-mask.
 */

	.section	.rodata
	.align	8
.Labsmask:
	.quad	0x7fffffffffffffff

	.text
	.globl	lu
	.type	lu, @function
lu:
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	%rdi, %r12		/* r12 = n               */
	movq	%rsi, %r13		/* r13 = A               */
	movq	%rdx, %r14		/* r14 = ipiv            */

	leaq	(,%r12,8), %r8		/* r8 = 8*n (row stride) */

	vmovsd	.Labsmask(%rip), %xmm7	/* xmm7 = 0x7ff...ff     */

	xorl	%ebp, %ebp		/* info = 0              */
	xorl	%r15d, %r15d		/* k = 0                 */

	/* ------------------- outer loop over k ------------------- */
.Lk_loop:
	cmpq	%r12, %r15
	jge	.Lk_done

	movq	%r15, %r9
	imulq	%r8, %r9
	addq	%r13, %r9		/* r9  = &A[k][0]        */
	leaq	(%r9,%r15,8), %r11	/* r11 = &A[k][k]        */

	/* ------------------- pivot search ------------------- */
	vmovsd	(%r11), %xmm0
	vandpd	%xmm7, %xmm0, %xmm0	/* xmm0 = |A[k][k]|      */

	movq	%r15, %rbx		/* p = k                 */
	leaq	(%r11,%r8), %rdx	/* rdx = &A[k+1][k]      */
	leaq	1(%r15), %rcx		/* i = k+1               */

.Lpiv_loop:
	cmpq	%r12, %rcx
	jge	.Lpiv_done
	vmovsd	(%rdx), %xmm1
	vandpd	%xmm7, %xmm1, %xmm1
	vucomisd %xmm0, %xmm1
	jbe	.Lpiv_next		/* not really greater      */
	vmovapd	%xmm1, %xmm0
	movq	%rcx, %rbx		/* p = i                   */
.Lpiv_next:
	addq	%r8, %rdx
	incq	%rcx
	jmp	.Lpiv_loop
.Lpiv_done:

	movq	%rbx, (%r14,%r15,8)	/* ipiv[k] = p             */

	movq	%rbx, %rax
	imulq	%r8, %rax
	leaq	(%r13,%rax), %r10	/* r10 = &A[p][0]          */

	/* if (A[p*n+k] != 0.0)  -- true for NaN as in C */
	vxorpd	%xmm2, %xmm2, %xmm2
	vmovsd	(%r10,%r15,8), %xmm1
	vucomisd %xmm2, %xmm1
	jne	.Lnonzero
	jp	.Lnonzero		/* unordered (NaN) != 0.0  */
	jmp	.Lpivot_zero

	/* ------------------- non-zero pivot ------------------- */
.Lnonzero:
	/* swap rows k and p (full rows) if p != k */
	cmpq	%r15, %rbx
	je	.Lnoswap
	movq	%r12, %rax		/* n doubles               */
	xorq	%rsi, %rsi
.Lswap_vec:
	cmpq	$4, %rax
	jl	.Lswap_tail
	vmovupd	(%r9,%rsi), %ymm0
	vmovupd	(%r10,%rsi), %ymm1
	vmovupd	%ymm0, (%r10,%rsi)
	vmovupd	%ymm1, (%r9,%rsi)
	addq	$32, %rsi
	subq	$4, %rax
	jmp	.Lswap_vec
.Lswap_tail:
	testq	%rax, %rax
	jle	.Lnoswap
.Lswap_scal:
	vmovsd	(%r9,%rsi), %xmm0
	vmovsd	(%r10,%rsi), %xmm1
	vmovsd	%xmm0, (%r10,%rsi)
	vmovsd	%xmm1, (%r9,%rsi)
	addq	$8, %rsi
	decq	%rax
	jne	.Lswap_scal
.Lnoswap:

	/* multipliers:  A[i][k] /= A[k][k]   for i = k+1 .. n-1 */
	leaq	(%r9,%r15,8), %r11	/* r11 = &A[k][k]          */
	vmovsd	(%r11), %xmm0		/* pivot value             */
	leaq	(%r11,%r8), %rsi	/* rsi = &A[k+1][k]        */
	leaq	1(%r15), %rcx		/* i = k+1                 */
.Ldiv_loop:
	cmpq	%r12, %rcx
	jge	.Lupdate
	vmovsd	(%rsi), %xmm1
	vdivsd	%xmm0, %xmm1, %xmm1
	vmovsd	%xmm1, (%rsi)
	addq	%r8, %rsi
	incq	%rcx
	jmp	.Ldiv_loop

	/* ------------------- trailing update ------------------- */
	/* A[i][j] -= A[i][k] * A[k][j],  i,k = k+1..n-1, j = k+1..n-1 */
.Lupdate:
	movq	%r12, %r11
	subq	%r15, %r11
	decq	%r11			/* r11 = m = n - k - 1     */
	jle	.Lk_next
	leaq	(%r9,%r15,8), %r10	/* r10 = &A[k][k]          */
	leaq	8(%r10), %rdi		/* rdi = &A[k][k+1]        */
	leaq	(%r10,%r8), %rdx	/* rdx = &A[k+1][k]        */
	movq	%r11, %rbx		/* rows still to do        */

.Li_loop:
	vmovsd	(%rdx), %xmm0
	vbroadcastsd %xmm0, %ymm0	/* ymm0 = A[i][k] (x4)     */
	leaq	8(%rdx), %rcx		/* rcx = &A[i][k+1]        */
	movq	%r11, %rax		/* columns left            */
	xorq	%rsi, %rsi		/* byte offset             */

.Lj_vec8:
	cmpq	$8, %rax
	jl	.Lj_vec4
	vmovupd	(%rcx,%rsi), %ymm1
	vmovupd	(%rdi,%rsi), %ymm2
	vmulpd	%ymm0, %ymm2, %ymm3
	vsubpd	%ymm3, %ymm1, %ymm1
	vmovupd	%ymm1, (%rcx,%rsi)
	vmovupd	32(%rcx,%rsi), %ymm1
	vmovupd	32(%rdi,%rsi), %ymm2
	vmulpd	%ymm0, %ymm2, %ymm3
	vsubpd	%ymm3, %ymm1, %ymm1
	vmovupd	%ymm1, 32(%rcx,%rsi)
	addq	$64, %rsi
	subq	$8, %rax
	jmp	.Lj_vec8

.Lj_vec4:
	cmpq	$4, %rax
	jl	.Lj_scal
	vmovupd	(%rcx,%rsi), %ymm1
	vmovupd	(%rdi,%rsi), %ymm2
	vmulpd	%ymm0, %ymm2, %ymm3
	vsubpd	%ymm3, %ymm1, %ymm1
	vmovupd	%ymm1, (%rcx,%rsi)
	addq	$32, %rsi
	subq	$4, %rax
	jmp	.Lj_vec4

.Lj_scal:
	testq	%rax, %rax
	jle	.Li_next
.Lj_scal_loop:
	vmovsd	(%rcx,%rsi), %xmm1
	vmovsd	(%rdi,%rsi), %xmm2
	vmulsd	%xmm0, %xmm2, %xmm3
	vsubsd	%xmm3, %xmm1, %xmm1
	vmovsd	%xmm1, (%rcx,%rsi)
	addq	$8, %rsi
	decq	%rax
	jne	.Lj_scal_loop

.Li_next:
	addq	%r8, %rdx		/* next row                */
	decq	%rbx
	jne	.Li_loop

.Lk_next:
	incq	%r15
	jmp	.Lk_loop

	/* ------------------- zero pivot ------------------- */
.Lpivot_zero:
	testq	%rbp, %rbp		/* !info ?                 */
	jne	.Lk_next
	leaq	1(%r15), %rbp		/* info = k + 1            */
	jmp	.Lupdate		/* update still runs       */

	/* ------------------- epilogue ------------------- */
.Lk_done:
	vzeroupper
	movq	%rbp, %rax
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret
	.size	lu, .-lu

	.section	.note.GNU-stack,"",@progbits
