	.file	"mm3.S"
	.text

/*
 * void mm3(long ni, long nj, long nk, long nl, long nm,
 *          double *E, const double *A, const double *B,
 *          double *F, const double *C, const double *D,
 *          double *G)
 *
 *   E (ni x nj) = A (ni x nk) * B (nk x nj)
 *   F (nj x nl) = C (nj x nm) * D (nm x nl)
 *   G (ni x nl) = E (ni x nj) * F (nj x nl)
 *
 * All matrices are row-major.
 *
 * Register allocation used throughout:
 *   %rbx = ni, %r12 = nj, %r13 = nk, %r14 = nl, %r15 = nm
 *   %rbp frame: 16 = A, 24 = B, 32 = F, 40 = C, 48 = D, 56 = G, -56 = E
 *
 * Each product uses the "ikj" loop order with a broadcast scalar and a
 * 256-bit vector inner loop over the columns of the output row.
 */

	.globl	mm3
	.type	mm3, @function
mm3:
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$24, %rsp			/* align + slot for E */

	/* ---- save the arguments ---- */
	movq	%rdi, %rbx			/* ni */
	movq	%rsi, %r12			/* nj */
	movq	%rdx, %r13			/* nk */
	movq	%rcx, %r14			/* nl */
	movq	%r8,  %r15			/* nm */
	movq	%r9,  -56(%rbp)			/* E  */

	/* ==================================================================
	 *              Phase 1:   E = A * B       (ni x nk)(nk x nj)
	 * ================================================================== */

	/* zero E */
	movq	-56(%rbp), %rdi
	movq	%rbx, %rcx
	imulq	%r12, %rcx			/* ni*nj */
	xorq	%rax, %rax
	rep	stosq

	movq	-56(%rbp), %rdi			/* out row pointer  (E) */
	movq	16(%rbp), %rax			/* A element pointer */
	movq	%rbx, %rdx			/* i counter */
.Lrow1:
	movq	24(%rbp), %rcx			/* B row pointer */
	movq	%r13, %r11			/* k counter */
.Lk1:
	testq	%r11, %r11
	jz	.Lrow1_next

	vbroadcastsd (%rax), %ymm0		/* a = A[i][k] broadcast */
	movq	%rdi, %r8			/* &E[i][0] */
	movq	%rcx, %r9			/* &B[k][0] */
	movq	%r12, %r10			/* j remaining (nj) */

.Lj8_1:
	cmpq	$8, %r10
	jb	.Lj4_1
	vmovupd	(%r8), %ymm1
	vmovupd	32(%r8), %ymm3
	vmulpd	(%r9), %ymm0, %ymm2
	vmulpd	32(%r9), %ymm0, %ymm4
	vaddpd	%ymm2, %ymm1, %ymm1
	vaddpd	%ymm4, %ymm3, %ymm3
	vmovupd	%ymm1, (%r8)
	vmovupd	%ymm3, 32(%r8)
	addq	$64, %r8
	addq	$64, %r9
	subq	$8, %r10
	jmp	.Lj8_1

.Lj4_1:
	cmpq	$4, %r10
	jb	.Lj1_1
	vmovupd	(%r8), %ymm1
	vmulpd	(%r9), %ymm0, %ymm2
	vaddpd	%ymm2, %ymm1, %ymm1
	vmovupd	%ymm1, (%r8)
	addq	$32, %r8
	addq	$32, %r9
	subq	$4, %r10

.Lj1_1:
	testq	%r10, %r10
	jz	.Lk1_next
.Lj1_loop1:
	vmovsd	(%r8), %xmm1
	vmulsd	(%r9), %xmm0, %xmm2
	vaddsd	%xmm2, %xmm1, %xmm1
	vmovsd	%xmm1, (%r8)
	addq	$8, %r8
	addq	$8, %r9
	decq	%r10
	jnz	.Lj1_loop1

.Lk1_next:
	addq	$8, %rax			/* next column of A row */
	leaq	(%rcx,%r12,8), %rcx		/* next row of B */
	decq	%r11
	jnz	.Lk1

.Lrow1_next:
	leaq	(%rdi,%r12,8), %rdi		/* next row of E */
	decq	%rdx
	jnz	.Lrow1

	/* ==================================================================
	 *              Phase 2:   F = C * D       (nj x nm)(nm x nl)
	 * ================================================================== */

	/* zero F */
	movq	32(%rbp), %rdi
	movq	%r12, %rcx
	imulq	%r14, %rcx			/* nj*nl */
	xorq	%rax, %rax
	rep	stosq

	movq	32(%rbp), %rdi			/* out row pointer (F) */
	movq	40(%rbp), %rax			/* C element pointer */
	movq	%r12, %rdx			/* i counter (nj) */
.Lrow2:
	movq	48(%rbp), %rcx			/* D row pointer */
	movq	%r15, %r11			/* k counter (nm) */
.Lk2:
	testq	%r11, %r11
	jz	.Lrow2_next

	vbroadcastsd (%rax), %ymm0		/* c = C[i][k] broadcast */
	movq	%rdi, %r8
	movq	%rcx, %r9
	movq	%r14, %r10			/* j remaining (nl) */

.Lj8_2:
	cmpq	$8, %r10
	jb	.Lj4_2
	vmovupd	(%r8), %ymm1
	vmovupd	32(%r8), %ymm3
	vmulpd	(%r9), %ymm0, %ymm2
	vmulpd	32(%r9), %ymm0, %ymm4
	vaddpd	%ymm2, %ymm1, %ymm1
	vaddpd	%ymm4, %ymm3, %ymm3
	vmovupd	%ymm1, (%r8)
	vmovupd	%ymm3, 32(%r8)
	addq	$64, %r8
	addq	$64, %r9
	subq	$8, %r10
	jmp	.Lj8_2

.Lj4_2:
	cmpq	$4, %r10
	jb	.Lj1_2
	vmovupd	(%r8), %ymm1
	vmulpd	(%r9), %ymm0, %ymm2
	vaddpd	%ymm2, %ymm1, %ymm1
	vmovupd	%ymm1, (%r8)
	addq	$32, %r8
	addq	$32, %r9
	subq	$4, %r10

.Lj1_2:
	testq	%r10, %r10
	jz	.Lk2_next
.Lj1_loop2:
	vmovsd	(%r8), %xmm1
	vmulsd	(%r9), %xmm0, %xmm2
	vaddsd	%xmm2, %xmm1, %xmm1
	vmovsd	%xmm1, (%r8)
	addq	$8, %r8
	addq	$8, %r9
	decq	%r10
	jnz	.Lj1_loop2

.Lk2_next:
	addq	$8, %rax			/* next column of C row */
	leaq	(%rcx,%r14,8), %rcx		/* next row of D */
	decq	%r11
	jnz	.Lk2

.Lrow2_next:
	leaq	(%rdi,%r14,8), %rdi		/* next row of F */
	decq	%rdx
	jnz	.Lrow2

	/* ==================================================================
	 *              Phase 3:   G = E * F       (ni x nj)(nj x nl)
	 * ================================================================== */

	/* zero G */
	movq	56(%rbp), %rdi
	movq	%rbx, %rcx
	imulq	%r14, %rcx			/* ni*nl */
	xorq	%rax, %rax
	rep	stosq

	movq	56(%rbp), %rdi			/* out row pointer (G) */
	movq	-56(%rbp), %rax			/* E element pointer */
	movq	%rbx, %rdx			/* i counter (ni) */
.Lrow3:
	movq	32(%rbp), %rcx			/* F row pointer */
	movq	%r12, %r11			/* k counter (nj) */
.Lk3:
	testq	%r11, %r11
	jz	.Lrow3_next

	vbroadcastsd (%rax), %ymm0		/* e = E[i][k] broadcast */
	movq	%rdi, %r8
	movq	%rcx, %r9
	movq	%r14, %r10			/* j remaining (nl) */

.Lj8_3:
	cmpq	$8, %r10
	jb	.Lj4_3
	vmovupd	(%r8), %ymm1
	vmovupd	32(%r8), %ymm3
	vmulpd	(%r9), %ymm0, %ymm2
	vmulpd	32(%r9), %ymm0, %ymm4
	vaddpd	%ymm2, %ymm1, %ymm1
	vaddpd	%ymm4, %ymm3, %ymm3
	vmovupd	%ymm1, (%r8)
	vmovupd	%ymm3, 32(%r8)
	addq	$64, %r8
	addq	$64, %r9
	subq	$8, %r10
	jmp	.Lj8_3

.Lj4_3:
	cmpq	$4, %r10
	jb	.Lj1_3
	vmovupd	(%r8), %ymm1
	vmulpd	(%r9), %ymm0, %ymm2
	vaddpd	%ymm2, %ymm1, %ymm1
	vmovupd	%ymm1, (%r8)
	addq	$32, %r8
	addq	$32, %r9
	subq	$4, %r10

.Lj1_3:
	testq	%r10, %r10
	jz	.Lk3_next
.Lj1_loop3:
	vmovsd	(%r8), %xmm1
	vmulsd	(%r9), %xmm0, %xmm2
	vaddsd	%xmm2, %xmm1, %xmm1
	vmovsd	%xmm1, (%r8)
	addq	$8, %r8
	addq	$8, %r9
	decq	%r10
	jnz	.Lj1_loop3

.Lk3_next:
	addq	$8, %rax			/* next column of E row */
	leaq	(%rcx,%r14,8), %rcx		/* next row of F */
	decq	%r11
	jnz	.Lk3

.Lrow3_next:
	leaq	(%rdi,%r14,8), %rdi		/* next row of G */
	decq	%rdx
	jnz	.Lrow3

	/* ---- epilogue ---- */
	vzeroupper
	addq	$24, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

	.size	mm3, .-mm3

	.section	.note.GNU-stack,"",@progbits
