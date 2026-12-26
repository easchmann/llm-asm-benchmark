/*
 * jacobi1d(long tsteps, long n, double *A, double *B)
 *
 *   for (step = 0; step < tsteps; ++step) {
 *       for (i = 1; i <= n-2; ++i)  B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0;
 *       for (i = 1; i <= n-2; ++i)  A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0;
 *   }
 *
 * System V AMD64 ABI:  rdi = tsteps, rsi = n, rdx = A, rcx = B
 *
 * Registers used: only caller-saved ones (rax, r8, r9, r11, ymm0-2, ymm15).
 * No stack frame, no calls, no callee-saved registers touched.
 *
 * Inner loops are executed twice (one pass per target array).  The vector
 * loop processes 4 interior elements per iteration and only touches
 * A[i-1 .. i+4] / B[i-1 .. i+4], so it is run while i+4 <= n-1; the rest is
 * finished by a scalar loop.  Indices written are always 1 .. n-2.
 * The summation order ((a[i-1]+a[i])+a[i+1]) and the IEEE division by 3.0
 * match the C reference exactly.
 */
	.text
	.p2align 4
	.globl	jacobi1d
	.type	jacobi1d,@function
jacobi1d:
	cmpq	$1, %rdi		/* tsteps < 1 -> nothing to do */
	jl	.Lret
	cmpq	$3, %rsi		/* n < 3     -> nothing to do   */
	jl	.Lret

	leaq	-2(%rsi), %r11		/* r11 = n-2 : last interior index  */
	vbroadcastsd .Lthree(%rip), %ymm15	/* ymm15 = (3,3,3,3)            */

.Ltstep:
	/* ---------------- pass 1: B[i] from A ---------------- */
	movq	$1, %r8			/* i = 1 */
.Lp1_vec:
	leaq	4(%r8), %rax		/* highest A index read is i+4   */
	cmpq	%rsi, %rax		/* needed: i+4 <= n-1  (unsigned) */
	jae	.Lp1_tail
	leaq	(%rdx,%r8,8), %r9	/* r9 = &A[i] */
	vmovupd	-8(%r9), %ymm0		/* A[i-1 .. i+2] */
	vmovupd	(%r9), %ymm1		/* A[i   .. i+3] */
	vmovupd	8(%r9), %ymm2		/* A[i+1 .. i+4] */
	vaddpd	%ymm1, %ymm0, %ymm0	/* (a[i-1]+a[i]) + ... */
	vaddpd	%ymm2, %ymm0, %ymm0	/* ... + a[i+1]      */
	vdivpd	%ymm15, %ymm0, %ymm0
	vmovupd	%ymm0, (%rcx,%r8,8)	/* B[i .. i+3] */
	addq	$4, %r8
	jmp	.Lp1_vec

.Lp1_tail:
	cmpq	%r11, %r8		/* while (i <= n-2) */
	jg	.Lp1_done
	leaq	(%rdx,%r8,8), %r9	/* r9 = &A[i] */
	vmovsd	-8(%r9), %xmm0
	vaddsd	(%r9), %xmm0, %xmm0
	vaddsd	8(%r9), %xmm0, %xmm0
	vdivsd	%xmm15, %xmm0, %xmm0	/* low lane of xmm15 is 3.0 */
	vmovsd	%xmm0, (%rcx,%r8,8)	/* B[i] */
	addq	$1, %r8
	jmp	.Lp1_tail
.Lp1_done:

	/* ---------------- pass 2: A[i] from B ---------------- */
	movq	$1, %r8			/* i = 1 */
.Lp2_vec:
	leaq	4(%r8), %rax		/* highest B index read is i+4 */
	cmpq	%rsi, %rax
	jae	.Lp2_tail
	leaq	(%rcx,%r8,8), %r9	/* r9 = &B[i] */
	vmovupd	-8(%r9), %ymm0		/* B[i-1 .. i+2] */
	vmovupd	(%r9), %ymm1		/* B[i   .. i+3] */
	vmovupd	8(%r9), %ymm2		/* B[i+1 .. i+4] */
	vaddpd	%ymm1, %ymm0, %ymm0
	vaddpd	%ymm2, %ymm0, %ymm0
	vdivpd	%ymm15, %ymm0, %ymm0
	vmovupd	%ymm0, (%rdx,%r8,8)	/* A[i .. i+3] */
	addq	$4, %r8
	jmp	.Lp2_vec

.Lp2_tail:
	cmpq	%r11, %r8		/* while (i <= n-2) */
	jg	.Lp2_done
	leaq	(%rcx,%r8,8), %r9	/* r9 = &B[i] */
	vmovsd	-8(%r9), %xmm0
	vaddsd	(%r9), %xmm0, %xmm0
	vaddsd	8(%r9), %xmm0, %xmm0
	vdivsd	%xmm15, %xmm0, %xmm0
	vmovsd	%xmm0, (%rdx,%r8,8)	/* A[i] */
	addq	$1, %r8
	jmp	.Lp2_tail
.Lp2_done:

	subq	$1, %rdi		/* one timestep finished */
	jnz	.Ltstep

.Lret:
	ret
	.size	jacobi1d, .-jacobi1d

	.section	.rodata
	.p2align	3
.Lthree:
	.double	3.0

	.section	.note.GNU-stack,"",@progbits
