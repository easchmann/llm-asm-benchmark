	.text
	.globl	mm3
	.type	mm3, @function

/*
 * void mm3(long ni, long nj, long nk, long nl, long nm,
 *          double *E, const double *A, const double *B,
 *          double *F, const double *C, const double *D, double *G);
 *
 * System V AMD64:  %rdi=ni, %rsi=nj, %rdx=nk, %rcx=nl, %r8=nm, %r9=E
 * SP+8=A, SP+16=B, SP+24=F, SP+32=C, SP+40=D, SP+48=G (on entry)
 */
mm3:
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	/* sizes stay in %rdi/%rsi/%rdx/%rcx/%r8, E stays in %r9.
	 * Callee-saved registers are used as working registers.
	 * After the 6 pushes the stack arguments are at:
	 *   A=56(%rsp)  B=64(%rsp)  F=72(%rsp)  C=80(%rsp)  D=88(%rsp)  G=96(%rsp)
	 *
	 * Common register usage for a product  X = Y*Z  (p x q):
	 *   %rbx  = row index i
	 *   %r13  = &X[i][0]   (advances by 8*q per row)
	 *   %r14  = &Y[i][0]   (advances by 8*r per row)
	 *   %rbp  = inner index k
	 *   %r12  = &Z[0][0]   (restart of Z per row)
	 *   %r15  = &Z[k][0]   (advances by 8*q per k)
	 *   %rax  = column index j
	 *   %r10  = q & -4     (end of the 4-wide vector part)
	 */

	/* ==================================================================
	   1)  E = A * B :  p = ni(%rdi), r = nk(%rdx), q = nj(%rsi)
	       X = E in %r9, Y = A at 56(%rsp), Z = B at 64(%rsp)
	   ================================================================== */

	movq	56(%rsp), %r14		/* &A[i][0] */
	movq	64(%rsp), %r12		/* &B[0][0] */
	movq	%r9, %r13		/* &E[i][0] */
	movq	%rsi, %r10
	andq	$-4, %r10		/* q & -4 */
	xorq	%rbx, %rbx		/* i = 0 */

.L1row:
	/* zero row i of E (E's contents are undefined) */
	vpxor	%xmm0, %xmm0, %xmm0
	xorq	%rax, %rax
.L1zv:
	cmpq	%r10, %rax
	jge	.L1zs
	vmovups	%ymm0, (%r13, %rax, 8)
	addq	$4, %rax
	jmp	.L1zv
.L1zs:
	cmpq	%rsi, %rax
	jge	.L1zd
	movq	$0, (%r13, %rax, 8)
	addq	$1, %rax
	jmp	.L1zs
.L1zd:

	/* accumulate E[i][j] += A[i][k] * B[k][j] */
	movq	%r12, %r15
	xorq	%rbp, %rbp		/* k = 0 */
.L1k:
	cmpq	%rdx, %rbp
	jge	.L1kdone
	vbroadcastsd	(%r14, %rbp, 8), %ymm0
	xorq	%rax, %rax
.L1kv:
	cmpq	%r10, %rax
	jge	.L1kt
	vmovups	(%r15, %rax, 8), %ymm1
	vmovups	(%r13, %rax, 8), %ymm2
	vmulpd	%ymm0, %ymm1, %ymm1
	vaddpd	%ymm1, %ymm2, %ymm1
	vmovups	%ymm1, (%r13, %rax, 8)
	addq	$4, %rax
	jmp	.L1kv
.L1kt:
	cmpq	%rsi, %rax
	jge	.L1krow
	vmovsd	(%r15, %rax, 8), %xmm1
	vmovsd	(%r13, %rax, 8), %xmm2
	vmulsd	%xmm0, %xmm1, %xmm1
	vaddsd	%xmm1, %xmm2, %xmm1
	vmovsd	%xmm1, (%r13, %rax, 8)
	addq	$1, %rax
	jmp	.L1kt
.L1krow:
	addq	$1, %rbp
	leaq	(%r15, %rsi, 8), %r15	/* next row of B */
	jmp	.L1k
.L1kdone:

	leaq	(%r13, %rsi, 8), %r13	/* next row of E */
	leaq	(%r14, %rdx, 8), %r14	/* next row of A */
	addq	$1, %rbx
	cmpq	%rdi, %rbx
	jl	.L1row

	/* ==================================================================
	   2)  F = C * D :  p = nj(%rsi), r = nm(%r8), q = nl(%rcx)
	       X = F at 72(%rsp), Y = C at 80(%rsp), Z = D at 88(%rsp)
	   ================================================================== */

	movq	80(%rsp), %r14		/* &C[i][0] */
	movq	88(%rsp), %r12		/* &D[0][0] */
	movq	72(%rsp), %r13		/* &F[i][0] */
	movq	%rcx, %r10
	andq	$-4, %r10		/* q & -4 */
	xorq	%rbx, %rbx		/* i = 0 */

.L2row:
	vpxor	%xmm0, %xmm0, %xmm0
	xorq	%rax, %rax
.L2zv:
	cmpq	%r10, %rax
	jge	.L2zs
	vmovups	%ymm0, (%r13, %rax, 8)
	addq	$4, %rax
	jmp	.L2zv
.L2zs:
	cmpq	%rcx, %rax
	jge	.L2zd
	movq	$0, (%r13, %rax, 8)
	addq	$1, %rax
	jmp	.L2zs
.L2zd:

	movq	%r12, %r15
	xorq	%rbp, %rbp
.L2k:
	cmpq	%r8, %rbp
	jge	.L2kdone
	vbroadcastsd	(%r14, %rbp, 8), %ymm0
	xorq	%rax, %rax
.L2kv:
	cmpq	%r10, %rax
	jge	.L2kt
	vmovups	(%r15, %rax, 8), %ymm1
	vmovups	(%r13, %rax, 8), %ymm2
	vmulpd	%ymm0, %ymm1, %ymm1
	vaddpd	%ymm1, %ymm2, %ymm1
	vmovups	%ymm1, (%r13, %rax, 8)
	addq	$4, %rax
	jmp	.L2kv
.L2kt:
	cmpq	%rcx, %rax
	jge	.L2krow
	vmovsd	(%r15, %rax, 8), %xmm1
	vmovsd	(%r13, %rax, 8), %xmm2
	vmulsd	%xmm0, %xmm1, %xmm1
	vaddsd	%xmm1, %xmm2, %xmm1
	vmovsd	%xmm1, (%r13, %rax, 8)
	addq	$1, %rax
	jmp	.L2kt
.L2krow:
	addq	$1, %rbp
	leaq	(%r15, %rcx, 8), %r15	/* next row of D */
	jmp	.L2k
.L2kdone:

	leaq	(%r13, %rcx, 8), %r13	/* next row of F */
	leaq	(%r14, %r8, 8), %r14	/* next row of C */
	addq	$1, %rbx
	cmpq	%rsi, %rbx
	jl	.L2row

	/* ==================================================================
	   3)  G = E * F :  p = ni(%rdi), r = nj(%rsi), q = nl(%rcx)
	       X = G at 96(%rsp), Y = E in %r9, Z = F at 72(%rsp)
	   (E and F are complete now)
	   ================================================================== */

	movq	%r9, %r14		/* &E[i][0] */
	movq	72(%rsp), %r12		/* &F[0][0] */
	movq	96(%rsp), %r13		/* &G[i][0] */
	movq	%rcx, %r10
	andq	$-4, %r10		/* q & -4 */
	xorq	%rbx, %rbx		/* i = 0 */

.L3row:
	vpxor	%xmm0, %xmm0, %xmm0
	xorq	%rax, %rax
.L3zv:
	cmpq	%r10, %rax
	jge	.L3zs
	vmovups	%ymm0, (%r13, %rax, 8)
	addq	$4, %rax
	jmp	.L3zv
.L3zs:
	cmpq	%rcx, %rax
	jge	.L3zd
	movq	$0, (%r13, %rax, 8)
	addq	$1, %rax
	jmp	.L3zs
.L3zd:

	movq	%r12, %r15
	xorq	%rbp, %rbp
.L3k:
	cmpq	%rsi, %rbp
	jge	.L3kdone
	vbroadcastsd	(%r14, %rbp, 8), %ymm0
	xorq	%rax, %rax
.L3kv:
	cmpq	%r10, %rax
	jge	.L3kt
	vmovups	(%r15, %rax, 8), %ymm1
	vmovups	(%r13, %rax, 8), %ymm2
	vmulpd	%ymm0, %ymm1, %ymm1
	vaddpd	%ymm1, %ymm2, %ymm1
	vmovups	%ymm1, (%r13, %rax, 8)
	addq	$4, %rax
	jmp	.L3kv
.L3kt:
	cmpq	%rcx, %rax
	jge	.L3krow
	vmovsd	(%r15, %rax, 8), %xmm1
	vmovsd	(%r13, %rax, 8), %xmm2
	vmulsd	%xmm0, %xmm1, %xmm1
	vaddsd	%xmm1, %xmm2, %xmm1
	vmovsd	%xmm1, (%r13, %rax, 8)
	addq	$1, %rax
	jmp	.L3kt
.L3krow:
	addq	$1, %rbp
	leaq	(%r15, %rcx, 8), %r15	/* next row of F */
	jmp	.L3k
.L3kdone:

	leaq	(%r13, %rcx, 8), %r13	/* next row of G */
	leaq	(%r14, %rsi, 8), %r14	/* next row of E */
	addq	$1, %rbx
	cmpq	%rdi, %rbx
	jl	.L3row

	/* --- done --- */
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
