/*
 * gesummv.s  --  x86-64, GNU as (AT&T syntax), System V AMD64 ABI
 *
 * void gesummv(long n, double alpha, double beta,
 *              const double *A, const double *B,
 *              double *tmp, const double *x, double *y);
 *
 * Computes   y[i] = alpha * sum_j A(i,j)*x[j] + beta * sum_j B(i,j)*x[j]
 *
 * A and B are n x n, row-major; tmp, x, y are vectors of length n.
 * tmp is used as the scratch vector  A*x.  256-bit AVX/AVX2 vectorisation
 * (8 doubles per step) with a 4-wide block and a 0..3 element scalar tail
 * to cover any n >= 1.  No external calls, no AVX-512.
 *
 * Register use on entry (System V):
 *   n -> %rdi, alpha -> %xmm0, beta -> %xmm1, A -> %rsi, B -> %rdx,
 *   tmp -> %rcx, x -> %r8, y -> %r9
 */

	.text

/*
 * dot_row  --  dot product of one matrix row (%r14) with x (%r12).
 * Result in the low 64 bits of %xmm8.
 * Clobbers: %r11, %rcx, %ymm0-%ymm3, %ymm8, %ymm9, %xmm10.
 * Reads constants kept in  %r15 (n) and %rsi ((n & ~7)*8).
 */
	.macro	dot_row
	vxorpd	%ymm8, %ymm8, %ymm8		/* accumulator 0 */
	vxorpd	%ymm9, %ymm9, %ymm9		/* accumulator 1 */
	vxorpd	%xmm10, %xmm10, %xmm10		/* scalar tail accumulator */
	xorq	%r11, %r11			/* byte offset j inside the row */

	testq	%rsi, %rsi
	jz	2f				/* n < 8: no 8-wide step */
	.p2align 4
1:						/* 8 doubles per iteration */
	vmovupd	(%r14, %r11), %ymm0
	vmovupd	32(%r14, %r11), %ymm1
	vmovupd	(%r12, %r11), %ymm2
	vmovupd	32(%r12, %r11), %ymm3
	vmulpd	%ymm2, %ymm0, %ymm0		/* A(i,j)*x(j)  */
	vmulpd	%ymm3, %ymm1, %ymm1		/* A(i,j)*x(j)  */
	vaddpd	%ymm0, %ymm8, %ymm8
	vaddpd	%ymm1, %ymm9, %ymm9
	addq	$64, %r11
	cmpq	%rsi, %r11
	jb	1b
2:
	testq	$4, %r15			/* if (n & 4) one 4-wide block */
	jz	3f
	vmovupd	(%r14, %r11), %ymm0
	vmovupd	(%r12, %r11), %ymm2
	vmulpd	%ymm2, %ymm0, %ymm0
	vaddpd	%ymm0, %ymm8, %ymm8
	addq	$32, %r11
3:
	movq	%r15, %rcx			/* tail length = n & 3  */
	andq	$3, %rcx
	jz	5f
	.p2align 4
4:
	vmovsd	(%r14, %r11), %xmm0
	vmovsd	(%r12, %r11), %xmm2
	vmulsd	%xmm2, %xmm0, %xmm0
	vaddsd	%xmm0, %xmm10, %xmm10
	addq	$8, %r11
	decq	%rcx
	jnz	4b
5:						/* horizontal reduction */
	vaddpd	%ymm9, %ymm8, %ymm8
	vextractf128	$1, %ymm8, %xmm9
	vaddpd	%xmm9, %xmm8, %xmm8		/* [s0, s1] */
	vpermilpd	$1, %xmm8, %xmm9		/* [s1, s0] */
	vaddsd	%xmm9, %xmm8, %xmm8		/* s0+s1 */
	vaddsd	%xmm10, %xmm8, %xmm8		/* plus tail terms */
	.endm

	.globl	gesummv
	.type	gesummv, @function
	.p2align 4
gesummv:
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	/* ---- long-lived register set-up --------------------------------- */
	movq	%rsi, %r14		/* %r14 = running matrix row ptr (A)   */
	movq	%r8,  %r12		/* %r12 = x                            */
	movq	%rcx, %r13		/* %r13 = running ptr into tmp         */
	movq	%r9,  %rbx		/* %rbx = running ptr into y           */
	vmovapd	%xmm0, %xmm6		/* %xmm6 = alpha                       */
	vmovapd	%xmm1, %xmm7		/* %xmm7 = beta                        */

	movq	%rdi, %r15		/* %r15 = n (kept to the end)          */
	movq	%rdi, %r10
	shlq	$3, %r10		/* %r10 = 8*n  (row stride in bytes)   */
	movq	%rdi, %rsi
	andq	$-8, %rsi
	shlq	$3, %rsi		/* %rsi = (n & ~7)*8  (8-wide limit)   */
					/* %rdx still holds B, used in pass 2  */

	/* ---- pass 1:  tmp = A*x ---------------------------------------- */
	movq	%r15, %rdi		/* row counter */
	.p2align 4
.Lrow_A:
	dot_row
	vmovsd	%xmm8, (%r13)		/* tmp[i] = dot(A_i, x) */
	addq	$8, %r13
	addq	%r10, %r14		/* next row of A */
	decq	%rdi
	jnz	.Lrow_A

	subq	%r10, %r13		/* reset %r13 to tmp[0] */
	movq	%rdx, %r14		/* %r14 = running matrix row ptr (B)   */

	/* ---- pass 2:  y = alpha*tmp + beta*(B*x) ------------------------ */
	movq	%r15, %rdi		/* row counter */
	.p2align 4
.Lrow_B:
	dot_row
	vmovsd	(%r13), %xmm0
	vmulsd	%xmm6, %xmm0, %xmm0	/* alpha * tmp[i]     */
	vmulsd	%xmm7, %xmm8, %xmm8	/* beta  * (B*x)[i]   */
	vaddsd	%xmm8, %xmm0, %xmm0
	vmovsd	%xmm0, (%rbx)		/* y[i]               */
	addq	$8, %r13
	addq	$8, %rbx
	addq	%r10, %r14		/* next row of B */
	decq	%rdi
	jnz	.Lrow_B

	vzeroupper

	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret

	.size	gesummv, .-gesummv

	.section	.note.GNU-stack,"",@progbits
