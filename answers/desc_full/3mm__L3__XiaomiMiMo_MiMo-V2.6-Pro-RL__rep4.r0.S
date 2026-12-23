/*
 * mm3  --  G = (A * B) * (C * D)
 *
 * void mm3(long ni, long nj, long nk, long nl, long nm,
 *          double *E, const double *A, const double *B,
 *          double *F, const double *C, const double *D, double *G);
 *
 * Row-major storage: element (i,j) of a matrix with c columns is at i*c + j.
 *   A : ni x nk,  B : nk x nj
 *   C : nj x nm,  D : nm x nl
 *   E : ni x nj   (scratch) = A*B
 *   F : nj x nl   (scratch) = C*D
 *   G : ni x nl   (output)  = E*F
 *
 * GNU assembler, AT&T syntax, System V AMD64 ABI, SSE2/AVX/AVX2 only.
 *
 * The three products are computed with the same scheme: for every output row
 * the row is first zeroed, then one scalar entry of the left matrix is
 * broadcast and multiplied-add into the whole row of the right matrix.  All
 * inner loops therefore have unit stride and are vectorised over 4 doubles,
 * with a scalar tail of 0..3 elements.
 */

	.text
	.globl	mm3
	.type	mm3, @function
mm3:
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	/* register arguments */
	movq	%rdi, %r12		/* ni */
	movq	%rsi, %r13		/* nj */
	movq	%rcx, %r14		/* nl */
	movq	%r8,  %rbx		/* nm */
	movq	%r9,  %rbp		/* E  (needed again in phase 3) */

	/*
	 * Stack arguments (after the six pushes):
	 *   56(%rsp)=A  64(%rsp)=B  72(%rsp)=F
	 *   80(%rsp)=C  88(%rsp)=D  96(%rsp)=G
	 */

	/* ---------------------------------------------------------------
	 * Phase 1:  E = A * B         (ni x nk) * (nk x nj) = ni x nj
	 * --------------------------------------------------------------- */
	leaq	(,%r13,8), %r15		/* bytes per row of E and B */
	movq	56(%rsp), %rdi		/* pA : walks A row by row */
	movq	64(%rsp), %r10		/* B base */
	movq	%rbp, %rsi		/* pE : current row of E */
	movq	%r12, %r8		/* i  = ni */

.L_i1:
	/* zero row i of E */
	vpxor	%ymm0, %ymm0, %ymm0
	movq	%rsi, %rcx
	movq	%r13, %rax
.L_z1:
	cmpq	$4, %rax
	jb	.L_z1s
	vmovupd	%ymm0, (%rcx)
	addq	$32, %rcx
	subq	$4, %rax
	jmp	.L_z1
.L_z1s:
	testq	%rax, %rax
	jz	.L_z1e
	vmovsd	%xmm0, (%rcx)
	addq	$8, %rcx
	decq	%rax
	jmp	.L_z1s
.L_z1e:

	movq	%r10, %r11		/* pB : current row of B */
	movq	%rdx, %r9		/* k  = nk */
.L_k1:
	testq	%r9, %r9
	jz	.L_k1e

	vbroadcastsd (%rdi), %ymm1	/* a = A(i,k) */
	movq	%rsi, %rcx		/* pE cursor */
	movq	%r13, %rax		/* j = nj */
.L_j1:
	cmpq	$4, %rax
	jb	.L_j1s
	vmovupd	(%rcx), %ymm2
	vmovupd	(%r11), %ymm3
	vmulpd	%ymm1, %ymm3, %ymm3
	vaddpd	%ymm2, %ymm3, %ymm2
	vmovupd	%ymm2, (%rcx)
	addq	$32, %rcx
	addq	$32, %r11
	subq	$4, %rax
	jmp	.L_j1
.L_j1s:
	testq	%rax, %rax
	jz	.L_j1e
	vmovsd	(%rcx), %xmm2
	vmovsd	(%r11), %xmm3
	vmulsd	%xmm1, %xmm3, %xmm3
	vaddsd	%xmm2, %xmm3, %xmm2
	vmovsd	%xmm2, (%rcx)
	addq	$8, %rcx
	addq	$8, %r11
	decq	%rax
	jmp	.L_j1s
.L_j1e:

	addq	$8, %rdi		/* next k : (i, k+1) */
	decq	%r9
	jnz	.L_k1
.L_k1e:

	addq	%r15, %rsi		/* next row of E */
	decq	%r8
	jnz	.L_i1

	/* ---------------------------------------------------------------
	 * Phase 2:  F = C * D         (nj x nm) * (nm x nl) = nj x nl
	 * --------------------------------------------------------------- */
	leaq	(,%r14,8), %r15		/* bytes per row of F and D */
	movq	80(%rsp), %rdi		/* pC : walks C row by row */
	movq	88(%rsp), %r10		/* D base */
	movq	72(%rsp), %rsi		/* pF : current row of F */
	movq	%r13, %r8		/* j  = nj */

.L_j2:
	/* zero row j of F */
	vpxor	%ymm0, %ymm0, %ymm0
	movq	%rsi, %rcx
	movq	%r14, %rax
.L_z2:
	cmpq	$4, %rax
	jb	.L_z2s
	vmovupd	%ymm0, (%rcx)
	addq	$32, %rcx
	subq	$4, %rax
	jmp	.L_z2
.L_z2s:
	testq	%rax, %rax
	jz	.L_z2e
	vmovsd	%xmm0, (%rcx)
	addq	$8, %rcx
	decq	%rax
	jmp	.L_z2s
.L_z2e:

	movq	%r10, %r11		/* pD : current row of D */
	movq	%rbx, %r9		/* m  = nm */
.L_m2:
	testq	%r9, %r9
	jz	.L_m2e

	vbroadcastsd (%rdi), %ymm1	/* c = C(j,m) */
	movq	%rsi, %rcx
	movq	%r14, %rax
.L_l2:
	cmpq	$4, %rax
	jb	.L_l2s
	vmovupd	(%rcx), %ymm2
	vmovupd	(%r11), %ymm3
	vmulpd	%ymm1, %ymm3, %ymm3
	vaddpd	%ymm2, %ymm3, %ymm2
	vmovupd	%ymm2, (%rcx)
	addq	$32, %rcx
	addq	$32, %r11
	subq	$4, %rax
	jmp	.L_l2
.L_l2s:
	testq	%rax, %rax
	jz	.L_l2e
	vmovsd	(%rcx), %xmm2
	vmovsd	(%r11), %xmm3
	vmulsd	%xmm1, %xmm3, %xmm3
	vaddsd	%xmm2, %xmm3, %xmm2
	vmovsd	%xmm2, (%rcx)
	addq	$8, %rcx
	addq	$8, %r11
	decq	%rax
	jmp	.L_l2s
.L_l2e:

	addq	$8, %rdi		/* next m : (j, m+1) */
	decq	%r9
	jnz	.L_m2
.L_m2e:

	addq	%r15, %rsi		/* next row of F */
	decq	%r8
	jnz	.L_j2

	/* ---------------------------------------------------------------
	 * Phase 3:  G = E * F         (ni x nj) * (nj x nl) = ni x nl
	 * --------------------------------------------------------------- */
	leaq	(,%r14,8), %r15		/* bytes per row of F and G */
	movq	%rbp, %rdi		/* pE : walks E row by row */
	movq	72(%rsp), %r10		/* F base */
	movq	96(%rsp), %rsi		/* pG : current row of G */
	movq	%r12, %r8		/* i  = ni */

.L_i3:
	/* zero row i of G */
	vpxor	%ymm0, %ymm0, %ymm0
	movq	%rsi, %rcx
	movq	%r14, %rax
.L_z3:
	cmpq	$4, %rax
	jb	.L_z3s
	vmovupd	%ymm0, (%rcx)
	addq	$32, %rcx
	subq	$4, %rax
	jmp	.L_z3
.L_z3s:
	testq	%rax, %rax
	jz	.L_z3e
	vmovsd	%xmm0, (%rcx)
	addq	$8, %rcx
	decq	%rax
	jmp	.L_z3s
.L_z3e:

	movq	%r10, %r11		/* pF : current row of F */
	movq	%r13, %r9		/* j  = nj */
.L_j3:
	vbroadcastsd (%rdi), %ymm1	/* e = E(i,j) */
	movq	%rsi, %rcx		/* pG cursor */
	movq	%r14, %rax		/* l = nl */
.L_l3:
	cmpq	$4, %rax
	jb	.L_l3s
	vmovupd	(%rcx), %ymm2
	vmovupd	(%r11), %ymm3
	vmulpd	%ymm1, %ymm3, %ymm3
	vaddpd	%ymm2, %ymm3, %ymm2
	vmovupd	%ymm2, (%rcx)
	addq	$32, %rcx
	addq	$32, %r11
	subq	$4, %rax
	jmp	.L_l3
.L_l3s:
	testq	%rax, %rax
	jz	.L_l3e
	vmovsd	(%rcx), %xmm2
	vmovsd	(%r11), %xmm3
	vmulsd	%xmm1, %xmm3, %xmm3
	vaddsd	%xmm2, %xmm3, %xmm2
	vmovsd	%xmm2, (%rcx)
	addq	$8, %rcx
	addq	$8, %r11
	decq	%rax
	jmp	.L_l3s
.L_l3e:

	addq	$8, %rdi		/* next j : (i, j+1)  */
	decq	%r9			/* pF already at next row */
	jnz	.L_j3

	addq	%r15, %rsi		/* next row of G (rdi already
					   advanced to the next row of E) */
	decq	%r8
	jnz	.L_i3

	/* ---------------------------------------------------------------
	 * Epilogue
	 * --------------------------------------------------------------- */
	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret

	.size	mm3, .-mm3

	.section	.note.GNU-stack,"",@progbits
