/* syrk:  C := beta*C + alpha*A*A^T   (lower triangle, j <= i, only)
 *
 *   void syrk(long n, long m, double alpha, double beta,
 *             double *C, const double *A)
 *
 *   rdi = n, rsi = m, xmm0 = alpha, xmm1 = beta, rdx = C, rcx = A
 *
 * For every (i,j) with j <= i:
 *     C[i*n+j] = beta*C[i*n+j] + alpha * dot(A[i*m+..], A[j*m+..])
 *
 * The dot products are evaluated four j-rows at a time (j .. j+3) so the
 * row A[i][*] is fetched once per four j-rows, and the four results are
 * written back with a single 256-bit store (C[i][j..j+3] is contiguous).
 * Only SSE2/AVX/AVX2 instructions are used (no FMA, no AVX-512).
 */
	.text
	.globl	syrk
	.type	syrk, @function
syrk:
	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$16, %rsp

	vbroadcastsd %xmm0, %ymm14		/* alpha x 4 (kept all along) */
	vbroadcastsd %xmm1, %ymm15		/* beta  x 4 (kept all along) */

	testq	%rdi, %rdi
	jle	.Ldone
	testq	%rsi, %rsi
	jl	.Ldone

	movq	%rsi, %r9
	shlq	$3, %r9				/* r9  = m*8  : A row stride  */
	movq	%rsi, %rbp
	andq	$-4, %rbp
	shlq	$3, %rbp			/* rbp = (m & ~3)*8           */
	movq	%rsi, %rax
	andq	$-8, %rax
	shlq	$3, %rax
	movq	%rax, (%rsp)			/* mem = (m & ~7)*8           */
	movq	%rdi, %r14
	shlq	$3, %r14			/* r14 = n*8  : C row stride  */

	movq	%rdx, %r13			/* r13 = &C[i][0]             */
	movq	%rcx, %r11			/* r11 = &A[i][0]             */
	xorq	%r8, %r8			/* i = 0                      */

/* ================================================================= */
.Li_loop:
	xorq	%rbx, %rbx			/* j = 0                      */
	movq	%rcx, %r10			/* r10 = &A[j][0]             */

/* ---------------- four j-rows per pass --------------------------- */
.Lj4_cond:
	leaq	3(%rbx), %rax
	cmpq	%r8, %rax
	jg	.Lj1_cond			/* need j+3 <= i              */

	vxorpd	%xmm0, %xmm0, %xmm0		/* acc for row j              */
	vxorpd	%xmm1, %xmm1, %xmm1		/* acc for row j+1            */
	vxorpd	%xmm2, %xmm2, %xmm2		/* acc for row j+2            */
	vxorpd	%xmm3, %xmm3, %xmm3		/* acc for row j+3            */

	movq	%r11, %rax			/* p_i                        */
	movq	%r10, %rdx			/* p_j0 ; p_j2 = (rdx,r9,2)   */
	leaq	(%r10,%r9), %rsi		/* p_j1 ; p_j3 = (rsi,r9,2)   */
	movq	%r11, %r12
	addq	%rbp, %r12			/* vector limit               */
	cmpq	%r12, %rax
	jge	.L4_red

.L4_k:
	vmovupd	(%rax), %ymm4
	vmulpd	(%rdx), %ymm4, %ymm5
	vmulpd	(%rdx,%r9,2), %ymm4, %ymm6
	vmulpd	(%rsi), %ymm4, %ymm7
	vmulpd	(%rsi,%r9,2), %ymm4, %ymm8
	vaddpd	%ymm5, %ymm0, %ymm0
	vaddpd	%ymm6, %ymm2, %ymm2
	vaddpd	%ymm7, %ymm1, %ymm1
	vaddpd	%ymm8, %ymm3, %ymm3
	addq	$32, %rax
	addq	$32, %rdx
	addq	$32, %rsi
	cmpq	%r12, %rax
	jl	.L4_k

.L4_red:					/* horizontal reductions      */
	vextractf128 $1, %ymm0, %xmm4
	vaddpd	%xmm4, %xmm0, %xmm0
	vhaddpd	%xmm0, %xmm0, %xmm0
	vextractf128 $1, %ymm1, %xmm4
	vaddpd	%xmm4, %xmm1, %xmm1
	vhaddpd	%xmm1, %xmm1, %xmm1
	vextractf128 $1, %ymm2, %xmm4
	vaddpd	%xmm4, %xmm2, %xmm2
	vhaddpd	%xmm2, %xmm2, %xmm2
	vextractf128 $1, %ymm3, %xmm4
	vaddpd	%xmm4, %xmm3, %xmm3
	vhaddpd	%xmm3, %xmm3, %xmm3

	movq	%r11, %r12
	addq	%r9, %r12			/* end of row i               */
	cmpq	%r12, %rax
	jge	.L4_fin
.L4_st:						/* scalar k-tail (m & 3)      */
	vmovsd	(%rax), %xmm4
	vmulsd	(%rdx), %xmm4, %xmm5
	vaddsd	%xmm5, %xmm0, %xmm0
	vmulsd	(%rdx,%r9,2), %xmm4, %xmm6
	vaddsd	%xmm6, %xmm2, %xmm2
	vmulsd	(%rsi), %xmm4, %xmm7
	vaddsd	%xmm7, %xmm1, %xmm1
	vmulsd	(%rsi,%r9,2), %xmm4, %xmm8
	vaddsd	%xmm8, %xmm3, %xmm3
	addq	$8, %rax
	addq	$8, %rdx
	addq	$8, %rsi
	cmpq	%r12, %rax
	jl	.L4_st

.L4_fin:
	vunpcklpd %xmm1, %xmm0, %xmm0		/* [d0 d1]                    */
	vunpcklpd %xmm3, %xmm2, %xmm2		/* [d2 d3]                    */
	vinsertf128 $1, %xmm2, %ymm0, %ymm0	/* [d0 d1 d2 d3]              */
	vmulpd	%ymm14, %ymm0, %ymm0
	leaq	(%r13,%rbx,8), %r15		/* &C[i][j]                   */
	vmovupd	(%r15), %ymm4
	vmulpd	%ymm15, %ymm4, %ymm4
	vaddpd	%ymm0, %ymm4, %ymm4
	vmovupd	%ymm4, (%r15)

	addq	$4, %rbx
	leaq	(%r10,%r9,4), %r10
	jmp	.Lj4_cond

/* ---------------- leftover j-rows, one at a time ----------------- */
.Lj1_cond:
	cmpq	%r8, %rbx
	jg	.Li_next			/* need j <= i                */

	vxorpd	%xmm0, %xmm0, %xmm0
	vxorpd	%xmm1, %xmm1, %xmm1
	movq	%r11, %rax
	movq	%r10, %rdx
	movq	%r11, %r12
	addq	(%rsp), %r12			/* 8-wide limit               */
	cmpq	%r12, %rax
	jge	.L1_k4
.L1_k8:
	vmovupd	(%rax), %ymm4
	vmulpd	(%rdx), %ymm4, %ymm4
	vaddpd	%ymm4, %ymm0, %ymm0
	vmovupd	32(%rax), %ymm5
	vmulpd	32(%rdx), %ymm5, %ymm5
	vaddpd	%ymm5, %ymm1, %ymm1
	addq	$64, %rax
	addq	$64, %rdx
	cmpq	%r12, %rax
	jl	.L1_k8
.L1_k4:
	movq	%r11, %r12
	addq	%rbp, %r12
	cmpq	%r12, %rax
	jge	.L1_red
	vmovupd	(%rax), %ymm4
	vmulpd	(%rdx), %ymm4, %ymm4
	vaddpd	%ymm4, %ymm0, %ymm0
	addq	$32, %rax
	addq	$32, %rdx
.L1_red:
	vaddpd	%ymm1, %ymm0, %ymm0
	vextractf128 $1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0
	vhaddpd	%xmm0, %xmm0, %xmm0

	movq	%r11, %r12
	addq	%r9, %r12
	cmpq	%r12, %rax
	jge	.L1_fin
.L1_st:
	vmovsd	(%rax), %xmm4
	vmulsd	(%rdx), %xmm4, %xmm4
	vaddsd	%xmm4, %xmm0, %xmm0
	addq	$8, %rax
	addq	$8, %rdx
	cmpq	%r12, %rax
	jl	.L1_st
.L1_fin:
	vmulsd	%xmm14, %xmm0, %xmm0
	leaq	(%r13,%rbx,8), %r15
	vmovsd	(%r15), %xmm4
	vmulsd	%xmm15, %xmm4, %xmm4
	vaddsd	%xmm0, %xmm4, %xmm4
	vmovsd	%xmm4, (%r15)

	incq	%rbx
	addq	%r9, %r10
	jmp	.Lj1_cond

.Li_next:
	addq	%r14, %r13			/* next C row                 */
	addq	%r9, %r11			/* next A row                 */
	incq	%r8
	cmpq	%rdi, %r8
	jl	.Li_loop

.Ldone:
	vzeroupper
	addq	$16, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret
	.size	syrk, .-syrk
	.section	.note.GNU-stack,"",@progbits
