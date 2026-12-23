/*
 * void jacobi2d(long tsteps, long n, double *A, double *B)
 *
 * System V AMD64 ABI:
 *   rdi = tsteps, rsi = n, rdx = A, rcx = B
 *
 * Per time step (interior 1 <= i,j <= n-2 only):
 *   B[i][j] = 0.2 * (A[i][j] + A[i][j-1] + A[i][j+1] + A[i-1][j] + A[i+1][j])
 *   A[i][j] = 0.2 * (B[i][j] + B[i][j-1] + B[i][j+1] + B[i-1][j] + B[i+1][j])
 * Border rows/columns are never written.
 *
 * Register use after setup:
 *   rdi = time-step counter            rsi = n (unchanged)
 *   r9  = src (A or B), r10 = dst      r11 = row stride = n*8
 *   rbx = (n-1)*8   = column end offset (exclusive)
 *   rbp = (((n-2)*8) & ~31) + 8 = vector column-loop end offset
 *   rax = src row i-1, rdx = src row i, rcx = src row i+1, r12 = dst row i
 *   r8  = interior row counter         r13 = column byte offset
 *   ymm15 = 0.2 broadcast (xmm15 = scalar 0.2)
 */
	.text
	.globl	jacobi2d
	.type	jacobi2d, @function
jacobi2d:
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13

	/* defensive guards (the spec guarantees tsteps >= 1, n >= 3) */
	testq	%rdi, %rdi
	jle	.Lepilogue
	cmpq	$3, %rsi
	jl	.Lepilogue

	/* one-time setup */
	movq	%rsi, %r11
	shlq	$3, %r11			/* r11 = n*8 = row stride          */
	leaq	-8(%r11), %rbx			/* rbx = (n-1)*8 = column end      */
	leaq	-16(%r11), %rbp			/* rbp = (n-2)*8                   */
	andq	$-32, %rbp			/*   rounded down to a whole       */
	addq	$8, %rbp			/*   number of 4-double blocks +8  */

	vbroadcastsd	.LC02(%rip), %ymm15	/* ymm15 = {0.2, 0.2, 0.2, 0.2}    */

	movq	%rdx, %r9			/* r9  = src = A                   */
	movq	%rcx, %r10			/* r10 = dst = B                   */

	.p2align 4
.Ltstep:
	/* ---------------- pass 1: dst = 0.2 * stencil(src) ---------- */
	movq	%r9, %rax			/* row_up   = &src[0][0]           */
	leaq	(%r9,%r11), %rdx		/* row_mid  = &src[1][0]           */
	leaq	(%rdx,%r11), %rcx		/* row_down = &src[2][0]           */
	leaq	(%r10,%r11), %r12		/* row_dst  = &dst[1][0]           */
	leaq	-2(%rsi), %r8			/* r8 = n-2 interior rows          */

.Lrow1:
	movl	$8, %r13d			/* column offset: j = 1            */
.Lvcol1:					/* 4 doubles per iteration         */
	cmpq	%rbp, %r13
	jae	.Lscol1
	vmovupd	(%rdx,%r13), %ymm0		/* center                          */
	vaddpd	-8(%rdx,%r13), %ymm0, %ymm0	/* left                            */
	vaddpd	8(%rdx,%r13), %ymm0, %ymm0	/* right                           */
	vaddpd	(%rax,%r13), %ymm0, %ymm0	/* up                              */
	vaddpd	(%rcx,%r13), %ymm0, %ymm0	/* down                            */
	vmulpd	%ymm15, %ymm0, %ymm0		/* * 0.2                           */
	vmovupd	%ymm0, (%r12,%r13)
	addq	$32, %r13
	jmp	.Lvcol1
.Lscol1:					/* scalar tail (0..3 columns)      */
	cmpq	%rbx, %r13
	jae	.Lnext1
	vmovsd	(%rdx,%r13), %xmm0
	vaddsd	-8(%rdx,%r13), %xmm0, %xmm0
	vaddsd	8(%rdx,%r13), %xmm0, %xmm0
	vaddsd	(%rax,%r13), %xmm0, %xmm0
	vaddsd	(%rcx,%r13), %xmm0, %xmm0
	vmulsd	%xmm15, %xmm0, %xmm0
	vmovsd	%xmm0, (%r12,%r13)
	addq	$8, %r13
	jmp	.Lscol1
.Lnext1:
	addq	%r11, %rax			/* advance the four row pointers   */
	addq	%r11, %rdx
	addq	%r11, %rcx
	addq	%r11, %r12
	subq	$1, %r8
	jnz	.Lrow1

	xchgq	%r9, %r10			/* swap roles: now src=B, dst=A    */

	/* ---------------- pass 2: dst = 0.2 * stencil(src) ---------- */
	movq	%r9, %rax			/* row_up   = &src[0][0]           */
	leaq	(%r9,%r11), %rdx		/* row_mid  = &src[1][0]           */
	leaq	(%rdx,%r11), %rcx		/* row_down = &src[2][0]           */
	leaq	(%r10,%r11), %r12		/* row_dst  = &dst[1][0]           */
	leaq	-2(%rsi), %r8			/* r8 = n-2 interior rows          */

.Lrow2:
	movl	$8, %r13d			/* column offset: j = 1            */
.Lvcol2:					/* 4 doubles per iteration         */
	cmpq	%rbp, %r13
	jae	.Lscol2
	vmovupd	(%rdx,%r13), %ymm0		/* center                          */
	vaddpd	-8(%rdx,%r13), %ymm0, %ymm0	/* left                            */
	vaddpd	8(%rdx,%r13), %ymm0, %ymm0	/* right                           */
	vaddpd	(%rax,%r13), %ymm0, %ymm0	/* up                              */
	vaddpd	(%rcx,%r13), %ymm0, %ymm0	/* down                            */
	vmulpd	%ymm15, %ymm0, %ymm0		/* * 0.2                           */
	vmovupd	%ymm0, (%r12,%r13)
	addq	$32, %r13
	jmp	.Lvcol2
.Lscol2:					/* scalar tail (0..3 columns)      */
	cmpq	%rbx, %r13
	jae	.Lnext2
	vmovsd	(%rdx,%r13), %xmm0
	vaddsd	-8(%rdx,%r13), %xmm0, %xmm0
	vaddsd	8(%rdx,%r13), %xmm0, %xmm0
	vaddsd	(%rax,%r13), %xmm0, %xmm0
	vaddsd	(%rcx,%r13), %xmm0, %xmm0
	vmulsd	%xmm15, %xmm0, %xmm0
	vmovsd	%xmm0, (%r12,%r13)
	addq	$8, %r13
	jmp	.Lscol2
.Lnext2:
	addq	%r11, %rax			/* advance the four row pointers   */
	addq	%r11, %rdx
	addq	%r11, %rcx
	addq	%r11, %r12
	subq	$1, %r8
	jnz	.Lrow2

	xchgq	%r9, %r10			/* restore roles for next step     */
	subq	$1, %rdi
	jnz	.Ltstep

.Lepilogue:
	vzeroupper
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret
	.size	jacobi2d, .-jacobi2d

	.section	.rodata
	.align 8
.LC02:
	.double	0.2

	.section	.note.GNU-stack,"",@progbits
