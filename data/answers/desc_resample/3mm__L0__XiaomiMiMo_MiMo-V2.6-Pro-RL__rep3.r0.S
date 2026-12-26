/*
 *  mm3 --  G = (A*B) * (C*D)  computed as three separate matrix products
 *
 *  void mm3(long ni, long nj, long nk, long nl, long nm,
 *           double *E,            /* ni x nj */
 *           const double *A,      /* ni x nk */
 *           const double *B,      /* nk x nj */
 *           double *F,            /* nj x nl */
 *           const double *C,      /* nj x nm */
 *           const double *D,      /* nm x nl */
 *           double *G);           /* ni x nl */
 *
 *  System V AMD64:  %rdi=ni  %rsi=nj  %rdx=nk  %rcx=nl  %r8=nm  %r9=E
 *                   8(%rsp)=A  16(%rsp)=B  24(%rsp)=F
 *                  32(%rsp)=C  40(%rsp)=D  48(%rsp)=G
 *
 *  All matrices are stored row-major, element (i,j) of a matrix with c
 *  columns lives at index i*c + j.  E and F are scratch, G is the output.
 *
 *  The whole work is done by one generic blocked kernel (MACRO MATMUL) that
 *  computes   O[M][N] = P[M][K] * Q[K][N].
 *
 *  Kernel register convention on entry:
 *        %r8  = M  (rows of O and P)
 *        %r9  = N  (columns of O and Q)
 *        %r10 = K  (inner dimension)
 *        %rsi = Q  (base pointer)
 *        %rax = P  (base pointer of row 0)
 *        %rbx = O  (base pointer of row 0)
 *    clobbers %rcx,%rdx,%rdi,%rbp,%r11..%r15 and %ymm0..%ymm15;
 *    %rax,%rbx,%rsi,%r8,%r9,%r10 are preserved/moved and may be reused.
 *
 *  Structure:
 *   - output rows are processed in pairs (the Q rows are then shared);
 *     an odd last row is processed as a "degenerate" pair (row1 == row0),
 *     which is exact and always stays inside the arrays.
 *   - columns are processed in blocks of 16 (main kernel, 8 accumulators),
 *     then blocks of 4, then scalar columns for the 1..3 leftovers.
 *   - the inner sum always runs k = 0 .. K-1 with one accumulator per output
 *     element, so the rounding is exactly the same as in the reference C
 *     loop (multiply, then add, in order).
 *
 *  Only SSE2/AVX/AVX2 are used (no AVX-512), and no external function is
 *  called.
 */

	.text
	.globl	mm3
	.type	mm3, @function

/*===================== MATMUL kernel (see convention above) ==================*/
.macro	MATMUL
	leaq	(%rax,%r10,8), %r11	/* P row 1 base */
	leaq	(%rbx,%r9,8),  %rcx	/* O row 1 base */
	movq	%r8, %r15		/* rows remaining */

.Lrow\@:
	testq	%r15, %r15
	jle	.Lmmdone\@
	cmpq	$1, %r15
	jne	.Lpair\@
	movq	%rax, %r11		/* odd row: degenerate pair */
	movq	%rbx, %rcx
.Lpair\@:
	xorq	%r12, %r12		/* j = 0 (element index in the row) */

/* ---------------- main kernel: 16 columns x 2 rows ------------------------ */
.Lcol16\@:
	leaq	16(%r12), %rdi
	cmpq	%r9, %rdi
	jg	.Lcol4\@		/* less than 16 columns left */

	movq	%rax, %r13		/* p0 run pointer */
	movq	%r11, %r14		/* p1 run pointer */
	leaq	(%rsi,%r12,8), %rdx	/* q run pointer  (&Q[0][j]) */
	movq	%r10, %rbp		/* k counter */

	vxorpd	%ymm0, %ymm0, %ymm0	/* row0, cols j   .. j+3  */
	vxorpd	%ymm1, %ymm1, %ymm1	/* row0, cols j+4 .. j+7  */
	vxorpd	%ymm2, %ymm2, %ymm2	/* row0, cols j+8 .. j+11 */
	vxorpd	%ymm3, %ymm3, %ymm3	/* row0, cols j+12.. j+15 */
	vxorpd	%ymm4, %ymm4, %ymm4	/* row1, cols j   .. j+3  */
	vxorpd	%ymm5, %ymm5, %ymm5	/* row1, cols j+4 .. j+7  */
	vxorpd	%ymm6, %ymm6, %ymm6	/* row1, cols j+8 .. j+11 */
	vxorpd	%ymm7, %ymm7, %ymm7	/* row1, cols j+12.. j+15 */

.Lk16\@:
	vbroadcastsd	(%r13), %ymm8
	vbroadcastsd	(%r14), %ymm9
	vmovupd	(%rdx), %ymm10
	vmovupd	32(%rdx), %ymm11
	vmovupd	64(%rdx), %ymm12
	vmovupd	96(%rdx), %ymm13

	vmulpd	%ymm8, %ymm10, %ymm14
	vaddpd	%ymm14, %ymm0, %ymm0
	vmulpd	%ymm8, %ymm11, %ymm15
	vaddpd	%ymm15, %ymm1, %ymm1
	vmulpd	%ymm8, %ymm12, %ymm14
	vaddpd	%ymm14, %ymm2, %ymm2
	vmulpd	%ymm8, %ymm13, %ymm15
	vaddpd	%ymm15, %ymm3, %ymm3

	vmulpd	%ymm9, %ymm10, %ymm14
	vaddpd	%ymm14, %ymm4, %ymm4
	vmulpd	%ymm9, %ymm11, %ymm15
	vaddpd	%ymm15, %ymm5, %ymm5
	vmulpd	%ymm9, %ymm12, %ymm14
	vaddpd	%ymm14, %ymm6, %ymm6
	vmulpd	%ymm9, %ymm13, %ymm15
	vaddpd	%ymm15, %ymm7, %ymm7

	addq	$8, %r13
	addq	$8, %r14
	leaq	(%rdx,%r9,8), %rdx	/* next row of Q */
	decq	%rbp
	jnz	.Lk16\@

	leaq	(%rbx,%r12,8), %rdi
	leaq	(%rcx,%r12,8), %rbp
	vmovupd	%ymm0, (%rdi)
	vmovupd	%ymm1, 32(%rdi)
	vmovupd	%ymm2, 64(%rdi)
	vmovupd	%ymm3, 96(%rdi)
	vmovupd	%ymm4, (%rbp)
	vmovupd	%ymm5, 32(%rbp)
	vmovupd	%ymm6, 64(%rbp)
	vmovupd	%ymm7, 96(%rbp)

	addq	$16, %r12
	jmp	.Lcol16\@

/* ---------------- medium kernel: 4 columns x 2 rows ----------------------- */
.Lcol4\@:
	leaq	4(%r12), %rdi
	cmpq	%r9, %rdi
	jg	.Lcol1\@		/* less than 4 columns left */

	movq	%rax, %r13
	movq	%r11, %r14
	leaq	(%rsi,%r12,8), %rdx
	movq	%r10, %rbp
	vxorpd	%ymm0, %ymm0, %ymm0	/* row0 accumulator */
	vxorpd	%ymm1, %ymm1, %ymm1	/* row1 accumulator */

.Lk4\@:
	vbroadcastsd	(%r13), %ymm2
	vbroadcastsd	(%r14), %ymm3
	vmovupd	(%rdx), %ymm4

	vmulpd	%ymm4, %ymm2, %ymm5
	vaddpd	%ymm5, %ymm0, %ymm0
	vmulpd	%ymm4, %ymm3, %ymm5
	vaddpd	%ymm5, %ymm1, %ymm1

	addq	$8, %r13
	addq	$8, %r14
	leaq	(%rdx,%r9,8), %rdx
	decq	%rbp
	jnz	.Lk4\@

	leaq	(%rbx,%r12,8), %rdi
	leaq	(%rcx,%r12,8), %rbp
	vmovupd	%ymm0, (%rdi)
	vmovupd	%ymm1, (%rbp)

	addq	$4, %r12
	jmp	.Lcol4\@

/* ---------------- scalar tail: 1 column x 2 rows -------------------------- */
.Lcol1\@:
	cmpq	%r9, %r12
	jge	.Lrowend\@

	movq	%rax, %r13
	movq	%r11, %r14
	leaq	(%rsi,%r12,8), %rdx
	movq	%r10, %rbp
	vxorpd	%xmm0, %xmm0, %xmm0
	vxorpd	%xmm1, %xmm1, %xmm1

.Lk1\@:
	vmovsd	(%r13), %xmm2
	vmulsd	(%rdx), %xmm2, %xmm2
	vaddsd	%xmm2, %xmm0, %xmm0
	vmovsd	(%r14), %xmm3
	vmulsd	(%rdx), %xmm3, %xmm3
	vaddsd	%xmm3, %xmm1, %xmm1

	addq	$8, %r13
	addq	$8, %r14
	leaq	(%rdx,%r9,8), %rdx
	decq	%rbp
	jnz	.Lk1\@

	leaq	(%rbx,%r12,8), %rdi
	leaq	(%rcx,%r12,8), %rbp
	vmovsd	%xmm0, (%rdi)
	vmovsd	%xmm1, (%rbp)

	addq	$1, %r12
	jmp	.Lcol1\@

/* ---------------- next row pair ------------------------------------------- */
.Lrowend\@:
	leaq	(%rax,%r10,8), %rax	/* P row 0 += K */
	leaq	(%r11,%r10,8), %r11	/* P row 1 += K */
	leaq	(%rbx,%r9,8), %rbx	/* O row 0 += N */
	leaq	(%rcx,%r9,8), %rcx	/* O row 1 += N */
	subq	$2, %r15
	jmp	.Lrow\@

.Lmmdone\@:
.endm
/*============================ end of MATMUL ================================*/


mm3:
	/* keep the callee saved registers we use */
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$128, %rsp

	/* spill the size arguments into our frame */
	movq	%rdi, (%rsp)		/* ni */
	movq	%rsi, 8(%rsp)		/* nj */
	movq	%rdx, 16(%rsp)		/* nk */
	movq	%rcx, 24(%rsp)		/* nl */
	movq	%r8, 32(%rsp)		/* nm */
	movq	%r9, 40(%rsp)		/* E  */

	/*
	 *  pointer arguments (masked by the pushes and the allocation):
	 *  A = 184(%rsp)   B = 192(%rsp)   F = 200(%rsp)
	 *  C = 208(%rsp)   D = 216(%rsp)   G = 224(%rsp)
	 */

	/* -------------------  E = A * B  =  (ni x nk) * (nk x nj) ------------ */
	movq	(%rsp), %r8		/* M = ni */
	movq	8(%rsp), %r9		/* N = nj */
	movq	16(%rsp), %r10		/* K = nk */
	movq	184(%rsp), %rax		/* P = A */
	movq	192(%rsp), %rsi		/* Q = B */
	movq	40(%rsp), %rbx		/* O = E */
	MATMUL

	/* -------------------  F = C * D  =  (nj x nm) * (nm x nl) ------------ */
	movq	8(%rsp), %r8		/* M = nj */
	movq	24(%rsp), %r9		/* N = nl */
	movq	32(%rsp), %r10		/* K = nm */
	movq	208(%rsp), %rax		/* P = C */
	movq	216(%rsp), %rsi		/* Q = D */
	movq	200(%rsp), %rbx		/* O = F */
	MATMUL

	/* -------------------  G = E * F  =  (ni x nj) * (nj x nl) ------------ */
	movq	(%rsp), %r8		/* M = ni */
	movq	24(%rsp), %r9		/* N = nl */
	movq	8(%rsp), %r10		/* K = nj */
	movq	40(%rsp), %rax		/* P = E */
	movq	200(%rsp), %rsi		/* Q = F */
	movq	224(%rsp), %rbx		/* O = G */
	MATMUL

	vzeroupper

	addq	$128, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret

	.size	mm3, .-mm3

	.section	.note.GNU-stack,"",@progbits
