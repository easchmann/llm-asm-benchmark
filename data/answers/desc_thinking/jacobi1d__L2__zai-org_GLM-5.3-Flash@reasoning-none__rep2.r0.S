/* --------------------------------------------------------------------------- *
 * jacobi1d(long tsteps, long n, double *A, double *B)
 *
 * Performs tsteps iterations of a 3-point Jacobi stencil:
 *     for t = 0 .. tsteps-1:
 *         for i = 1 .. n-2:  B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0
 *         for i = 1 .. n-2:  A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0
 * A[0], A[n-1], B[0], B[n-1] are fixed boundary values (never written).
 *
 * System V AMD64, GNU as, AT&T syntax
 *     rdi = tsteps, rsi = n, rdx = A, rcx = B
 *
 * Uses AVX/AVX2 (4-lane double) for the bulk, VEX-encoded scalar ops for
 * remainder lanes.  Division by 3 is done with real FP division so results
 * match the C expression (A[i-1] + A[i] + A[i+1]) / 3.0 bit-for-bit.
 * --------------------------------------------------------------------------- */
	.text
	.globl	jacobi1d
	.type	jacobi1d, @function
jacobi1d:
	endbr64
	push	%r12
	push	%r13
	push	%r14

	/* r13 = m = n - 2 : number of interior points (n >= 3 -> m >= 1) */
	lea	-2(%rsi), %r13
	mov	%r13, %r12
	shr	$2, %r12		/* r12 = m / 4 : full 4-lane vector blocks */
	and	$3, %r13		/* r13 = m % 4 : scalar remainder elements */
	mov	%r12, %r14
	shl	$5, %r14		/* r14 = 32*(m/4): (i-1)*8 for first scalar tail element */

	vmovupd	.LCthree(%rip), %ymm4	/* {3.0, 3.0, 3.0, 3.0} */
	vmovsd	.LCthree(%rip), %xmm5	/* 3.0 */

	.p2align 4
.Lstep:
	/* ---------------- phase 1:  B[i] = (A[i-1] + A[i] + A[i+1]) / 3 -------- */
	test	%r12, %r12
	jz	2f
	mov	$8, %r9			/* r9 = 8*i, starting at i = 1 */
	mov	%r12, %r10
1:	vmovupd	-8(%rdx,%r9), %ymm0	/* A[i-1 .. i+2] */
	vmovupd	 (%rdx,%r9), %ymm1	/* A[i   .. i+3] */
	vmovupd	 8(%rdx,%r9), %ymm2	/* A[i+1 .. i+4] */
	vaddpd	%ymm0, %ymm1, %ymm1
	vaddpd	%ymm2, %ymm1, %ymm1
	vdivpd	%ymm4, %ymm1, %ymm1
	vmovupd	%ymm1, (%rcx,%r9)	/* B[i .. i+3] */
	add	$32, %r9
	dec	%r10
	jnz	1b

2:	test	%r13, %r13
	jz	4f
	mov	%r14, %r8		/* r8 = 8*(i-1), first tail i = 4*(m/4)+1 */
	mov	%r13, %r11
3:	vmovsd	 (%rdx,%r8), %xmm0	/* A[i-1] */
	vmovsd	 8(%rdx,%r8), %xmm1	/* A[i]   */
	vmovsd	16(%rdx,%r8), %xmm2	/* A[i+1] */
	vaddsd	%xmm1, %xmm0, %xmm0
	vaddsd	%xmm2, %xmm0, %xmm0
	vdivsd	%xmm5, %xmm0, %xmm0
	vmovsd	%xmm0, 8(%rcx,%r8)	/* B[i] */
	add	$8, %r8
	dec	%r11
	jnz	3b

4:	/* ---------------- phase 2:  A[i] = (B[i-1] + B[i] + B[i+1]) / 3 -------- */
	test	%r12, %r12
	jz	6f
	mov	$8, %r9
	mov	%r12, %r10
5:	vmovupd	-8(%rcx,%r9), %ymm0	/* B[i-1 .. i+2] */
	vmovupd	 (%rcx,%r9), %ymm1	/* B[i   .. i+3] */
	vmovupd	 8(%rcx,%r9), %ymm2	/* B[i+1 .. i+4] */
	vaddpd	%ymm0, %ymm1, %ymm1
	vaddpd	%ymm2, %ymm1, %ymm1
	vdivpd	%ymm4, %ymm1, %ymm1
	vmovupd	%ymm1, (%rdx,%r9)	/* A[i .. i+3] */
	add	$32, %r9
	dec	%r10
	jnz	5b

6:	test	%r13, %r13
	jz	8f
	mov	%r14, %r8
	mov	%r13, %r11
7:	vmovsd	 (%rcx,%r8), %xmm0	/* B[i-1] */
	vmovsd	 8(%rcx,%r8), %xmm1	/* B[i]   */
	vmovsd	16(%rcx,%r8), %xmm2	/* B[i+1] */
	vaddsd	%xmm1, %xmm0, %xmm0
	vaddsd	%xmm2, %xmm0, %xmm0
	vdivsd	%xmm5, %xmm0, %xmm0
	vmovsd	%xmm0, 8(%rdx,%r8)	/* A[i] */
	add	$8, %r8
	dec	%r11
	jnz	7b

8:	dec	%rdi			/* one full step done */
	jnz	.Lstep

	vzeroupper
	pop	%r14
	pop	%r13
	pop	%r12
	ret
	.size	jacobi1d, .-jacobi1d

	.section	.rodata
	.balign	32
.LCthree:
	.double	3.0, 3.0, 3.0, 3.0
