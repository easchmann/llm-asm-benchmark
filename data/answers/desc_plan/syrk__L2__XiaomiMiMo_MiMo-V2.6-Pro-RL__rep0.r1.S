/*
 * syrk(long n, long m, double alpha, double beta, double *C, const double *A)
 *
 *   C = alpha * A * A' + beta * C     (lower triangle of C, j <= i, only)
 *   entries with j > i are never read and never written
 *
 * ABI (System V AMD64):
 *   n     %rdi   m     %rsi
 *   alpha %xmm0  beta  %xmm1
 *   C     %rdx   A     %rcx
 *
 * Row-major storage:
 *   A row stride = 8*m bytes
 *   C row stride = 8*n bytes, a row of C is a contiguous run of n doubles
 *
 * Triangle safety:
 *   - groups of 4 columns are stored only when j+3 <= i
 *   - single columns are stored only while j <= i (the diagonal is here)
 *
 * k-loop structure per dot product:
 *   main: 8 elements per iteration (two 4-wide chunks, row i loaded once)
 *   res4: 4 elements  (one 256-bit chunk)
 *   res2: 2 elements  (one 128-bit chunk, reduced to one scalar)
 *   res1: 1 element   (scalar)
 * The scalar contributions are accumulated in lane 0 of the tail registers.
 */

	.section	.text
	.p2align	4
	.globl	syrk
	.type	syrk, @function
syrk:
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	/* ---------- setup ---------- */
	movq	%rdi, %rbp		/* rbp = n                          */
	movq	%rsi, %r8
	salq	$3, %r8			/* r8  = 8*m : byte stride of a row of A   */
	movq	%rbp, %r9
	salq	$3, %r9			/* r9  = 8*n : byte stride of a row of C   */
	movq	%rdx, %r13		/* r13 = C                              */
	movq	%rcx, %r12		/* r12 = A                              */

	vbroadcastsd	%xmm0, %ymm14	/* alpha x 4                          */
	vbroadcastsd	%xmm1, %ymm15	/* beta  x 4                          */

	xorl	%edi, %edi		/* rdi  = i = 0                       */
	movq	%r12, %r14		/* r14  = &A[i][0]                    */
	movq	%r13, %r15		/* r15  = &C[i][0]                    */

	/* ---------- outer loop over i ---------- */
.Louter:
	movq	%r12, %r10		/* r10 = &A[j][0], j starts at 0      */
	movq	%r15, %r11		/* r11 = &C[i][j]                     */

	/* ----------------------------------------------------------
	 * quad loop: outputs j .. j+3, entered only when j+3 <= i
	 * ---------------------------------------------------------- */
.Lj4:
	leaq	(%r10,%r8,2), %rax
	addq	%r8, %rax		/* rax = &A[j+3][0]                   */
	cmpq	%r14, %rax		/* j+3 <= i ?                         */
	jg	.Lj1			/* no -> tail columns                 */

	leaq	(%r10,%r8), %rsi	/* rsi = &A[j+1][0]                   */
	leaq	(%rsi,%r8), %rdx	/* rdx = &A[j+2][0]                   */
	leaq	(%rdx,%r8), %rcx	/* rcx = &A[j+3][0]                   */

	vxorpd	%ymm5, %ymm5, %ymm5	/* acc0 (j)                           */
	vxorpd	%ymm6, %ymm6, %ymm6	/* acc1 (j+1)                         */
	vxorpd	%ymm7, %ymm7, %ymm7	/* acc2 (j+2)                         */
	vxorpd	%ymm8, %ymm8, %ymm8	/* acc3 (j+3)                         */
	vxorpd	%ymm9, %ymm9, %ymm9	/* scalar tails (lane 0 only)         */
	vxorpd	%ymm10, %ymm10, %ymm10
	vxorpd	%ymm11, %ymm11, %ymm11
	vxorpd	%ymm12, %ymm12, %ymm12
	xorq	%rax, %rax		/* byte offset 8*k inside the rows    */

	/* ---- k loop, 8 elements per iteration (two 4-wide chunks) ---- */
.Lq8tst:
	leaq	64(%rax), %rbx
	cmpq	%r8, %rbx		/* rax + 64 <= 8*m ?                  */
	jg	.Lq8end

	vmovupd	(%r14,%rax), %ymm0	/* row i , k .. k+3                   */
	vmovupd	(%r10,%rax), %ymm1
	vmulpd	%ymm1, %ymm0, %ymm1
	vaddpd	%ymm1, %ymm5, %ymm5
	vmovupd	(%rsi,%rax), %ymm2
	vmulpd	%ymm2, %ymm0, %ymm2
	vaddpd	%ymm2, %ymm6, %ymm6
	vmovupd	(%rdx,%rax), %ymm3
	vmulpd	%ymm3, %ymm0, %ymm3
	vaddpd	%ymm3, %ymm7, %ymm7
	vmovupd	(%rcx,%rax), %ymm4
	vmulpd	%ymm4, %ymm0, %ymm4
	vaddpd	%ymm4, %ymm8, %ymm8

	vmovupd	32(%r14,%rax), %ymm0	/* row i , k+4 .. k+7                 */
	vmovupd	32(%r10,%rax), %ymm1
	vmulpd	%ymm1, %ymm0, %ymm1
	vaddpd	%ymm1, %ymm5, %ymm5
	vmovupd	32(%rsi,%rax), %ymm2
	vmulpd	%ymm2, %ymm0, %ymm2
	vaddpd	%ymm2, %ymm6, %ymm6
	vmovupd	32(%rdx,%rax), %ymm3
	vmulpd	%ymm3, %ymm0, %ymm3
	vaddpd	%ymm3, %ymm7, %ymm7
	vmovupd	32(%rcx,%rax), %ymm4
	vmulpd	%ymm4, %ymm0, %ymm4
	vaddpd	%ymm4, %ymm8, %ymm8

	addq	$64, %rax
	jmp	.Lq8tst
.Lq8end:

	/* ---- residue: 4 elements ---- */
	leaq	32(%rax), %rbx
	cmpq	%r8, %rbx
	jg	.Lq2tst
	vmovupd	(%r14,%rax), %ymm0
	vmovupd	(%r10,%rax), %ymm1
	vmulpd	%ymm1, %ymm0, %ymm1
	vaddpd	%ymm1, %ymm5, %ymm5
	vmovupd	(%rsi,%rax), %ymm2
	vmulpd	%ymm2, %ymm0, %ymm2
	vaddpd	%ymm2, %ymm6, %ymm6
	vmovupd	(%rdx,%rax), %ymm3
	vmulpd	%ymm3, %ymm0, %ymm3
	vaddpd	%ymm3, %ymm7, %ymm7
	vmovupd	(%rcx,%rax), %ymm4
	vmulpd	%ymm4, %ymm0, %ymm4
	vaddpd	%ymm4, %ymm8, %ymm8
	addq	$32, %rax

	/* ---- residue: 2 elements ----
	 * The two products are folded to one scalar before they enter the
	 * tail accumulator, so the tail never needs a second lane.  */
.Lq2tst:
	leaq	16(%rax), %rbx
	cmpq	%r8, %rbx
	jg	.Lq1tst
	vmovupd	(%r14,%rax), %xmm0
	vmovupd	(%r10,%rax), %xmm1
	vmulpd	%xmm1, %xmm0, %xmm1
	vhaddpd	%xmm1, %xmm1, %xmm1	/* lane0 = p0 + p1                    */
	vaddsd	%xmm1, %xmm9, %xmm9
	vmovupd	(%rsi,%rax), %xmm2
	vmulpd	%xmm2, %xmm0, %xmm2
	vhaddpd	%xmm2, %xmm2, %xmm2
	vaddsd	%xmm2, %xmm10, %xmm10
	vmovupd	(%rdx,%rax), %xmm3
	vmulpd	%xmm3, %xmm0, %xmm3
	vhaddpd	%xmm3, %xmm3, %xmm3
	vaddsd	%xmm3, %xmm11, %xmm11
	vmovupd	(%rcx,%rax), %xmm4
	vmulpd	%xmm4, %xmm0, %xmm4
	vhaddpd	%xmm4, %xmm4, %xmm4
	vaddsd	%xmm4, %xmm12, %xmm12
	addq	$16, %rax

	/* ---- residue: 1 element ---- */
.Lq1tst:
	leaq	8(%rax), %rbx
	cmpq	%r8, %rbx
	jg	.Lqdot
	vmovsd	(%r14,%rax), %xmm0
	vmovsd	(%r10,%rax), %xmm1
	vmulsd	%xmm1, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm9, %xmm9
	vmovsd	(%rsi,%rax), %xmm2
	vmulsd	%xmm2, %xmm0, %xmm2
	vaddsd	%xmm2, %xmm10, %xmm10
	vmovsd	(%rdx,%rax), %xmm3
	vmulsd	%xmm3, %xmm0, %xmm3
	vaddsd	%xmm3, %xmm11, %xmm11
	vmovsd	(%rcx,%rax), %xmm4
	vmulsd	%xmm4, %xmm0, %xmm4
	vaddsd	%xmm4, %xmm12, %xmm12

	/* ---- horizontal reductions ---- */
.Lqdot:
	vextractf128	$1, %ymm5, %xmm13
	vaddpd	%xmm13, %xmm5, %xmm5
	vshufpd	$1, %xmm5, %xmm5, %xmm13
	vaddsd	%xmm13, %xmm5, %xmm5
	vaddsd	%xmm9, %xmm5, %xmm5		/* dot(i, j)   */

	vextractf128	$1, %ymm6, %xmm13
	vaddpd	%xmm13, %xmm6, %xmm6
	vshufpd	$1, %xmm6, %xmm6, %xmm13
	vaddsd	%xmm13, %xmm6, %xmm6
	vaddsd	%xmm10, %xmm6, %xmm6		/* dot(i, j+1) */

	vunpcklpd	%xmm6, %xmm5, %xmm5	/* [d0, d1]    */

	vextractf128	$1, %ymm7, %xmm13
	vaddpd	%xmm13, %xmm7, %xmm7
	vshufpd	$1, %xmm7, %xmm7, %xmm13
	vaddsd	%xmm13, %xmm7, %xmm7
	vaddsd	%xmm11, %xmm7, %xmm7		/* dot(i, j+2) */

	vextractf128	$1, %ymm8, %xmm13
	vaddpd	%xmm13, %xmm8, %xmm8
	vshufpd	$1, %xmm8, %xmm8, %xmm13
	vaddsd	%xmm13, %xmm8, %xmm8
	vaddsd	%xmm12, %xmm8, %xmm8		/* dot(i, j+3) */

	vunpcklpd	%xmm8, %xmm7, %xmm7	/* [d2, d3]    */
	vinsertf128	$1, %xmm7, %ymm5, %ymm5	/* [d0 d1 d2 d3] */

	/* ---- C[i][j .. j+3] = alpha*dot + beta*C[i][j .. j+3] ---- */
	vmulpd	%ymm14, %ymm5, %ymm5		/* alpha * dot   */
	vmovupd	(%r11), %ymm13
	vmulpd	%ymm15, %ymm13, %ymm13		/* beta * C      */
	vaddpd	%ymm13, %ymm5, %ymm5
	vmovupd	%ymm5, (%r11)			/* all 4 columns satisfy j <= i */

	addq	$32, %r11			/* &C[i][j+4]    */
	leaq	(%r10,%r8,4), %r10		/* &A[j+4][0]    */
	jmp	.Lj4

	/* ----------------------------------------------------------
	 * single-column loop: j = ..., i      (the diagonal is here)
	 * ---------------------------------------------------------- */
.Lj1:
	cmpq	%r14, %r10			/* j <= i ?      */
	jg	.Lnexti

	vxorpd	%ymm5, %ymm5, %ymm5		/* vector acc    */
	vxorpd	%ymm9, %ymm9, %ymm9		/* scalar tail   */
	xorq	%rax, %rax

	/* ---- k loop, 8 elements ---- */
.Ls8tst:
	leaq	64(%rax), %rbx
	cmpq	%r8, %rbx
	jg	.Ls4tst
	vmovupd	(%r14,%rax), %ymm0
	vmovupd	(%r10,%rax), %ymm1
	vmulpd	%ymm1, %ymm0, %ymm1
	vaddpd	%ymm1, %ymm5, %ymm5
	vmovupd	32(%r14,%rax), %ymm0
	vmovupd	32(%r10,%rax), %ymm1
	vmulpd	%ymm1, %ymm0, %ymm1
	vaddpd	%ymm1, %ymm5, %ymm5
	addq	$64, %rax
	jmp	.Ls8tst
.Ls4tst:

	/* ---- residue: 4 ---- */
	leaq	32(%rax), %rbx
	cmpq	%r8, %rbx
	jg	.Ls2tst
	vmovupd	(%r14,%rax), %ymm0
	vmovupd	(%r10,%rax), %ymm1
	vmulpd	%ymm1, %ymm0, %ymm1
	vaddpd	%ymm1, %ymm5, %ymm5
	addq	$32, %rax

	/* ---- residue: 2 (folded to one scalar) ---- */
.Ls2tst:
	leaq	16(%rax), %rbx
	cmpq	%r8, %rbx
	jg	.Ls1tst
	vmovupd	(%r14,%rax), %xmm0
	vmovupd	(%r10,%rax), %xmm1
	vmulpd	%xmm1, %xmm0, %xmm1
	vhaddpd	%xmm1, %xmm1, %xmm1	/* lane0 = p0 + p1 */
	vaddsd	%xmm1, %xmm9, %xmm9
	addq	$16, %rax

	/* ---- residue: 1 ---- */
.Ls1tst:
	leaq	8(%rax), %rbx
	cmpq	%r8, %rbx
	jg	.Lsdot
	vmovsd	(%r14,%rax), %xmm0
	vmovsd	(%r10,%rax), %xmm1
	vmulsd	%xmm1, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm9, %xmm9

.Lsdot:
	vextractf128	$1, %ymm5, %xmm13
	vaddpd	%xmm13, %xmm5, %xmm5
	vshufpd	$1, %xmm5, %xmm5, %xmm13
	vaddsd	%xmm13, %xmm5, %xmm5
	vaddsd	%xmm9, %xmm5, %xmm5		/* dot = xmm5    */

	/* ---- C[i][j] = alpha*dot + beta*C[i][j] ---- */
	vmulsd	%xmm14, %xmm5, %xmm5		/* alpha * dot   */
	vmovsd	(%r11), %xmm13
	vmulsd	%xmm15, %xmm13, %xmm13		/* beta * C[i][j]*/
	vaddsd	%xmm13, %xmm5, %xmm5
	vmovsd	%xmm5, (%r11)			/* exactly 8 bytes */

	addq	$8, %r11			/* &C[i][j+1]    */
	addq	%r8, %r10			/* &A[j+1][0]    */
	jmp	.Lj1

	/* ---------- next row ---------- */
.Lnexti:
	addq	%r8, %r14			/* next row of A */
	addq	%r9, %r15			/* next row of C */
	addq	$1, %rdi			/* i++           */
	cmpq	%rbp, %rdi
	jl	.Louter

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
