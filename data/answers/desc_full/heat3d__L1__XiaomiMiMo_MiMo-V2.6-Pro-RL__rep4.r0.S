/*
 * void heat3d(long tsteps, long n, double *A, double *B);
 *
 * System V AMD64 ABI :  rdi = tsteps, rsi = n, rdx = A, rcx = B
 *
 * A / B are n x n x n, element (i,j,k) lives at (i*n + j)*n + k
 * (k is the fastest running index, hence k is the vectorised dimension).
 *
 * Per time step, for all 1 <= i,j,k <= n-2:
 *    B = A + 0.125*(A[i+1] - 2*A + A[i-1])
 *            + 0.125*(A[j+1] - 2*A + A[j-1])
 *            + 0.125*(A[k+1] - 2*A + A[k-1])
 * and then the roles of A and B are exchanged.
 * The evaluation order is kept exactly as written above
 *
 * Register use inside the loops
 *   r8  = 8*n*n   (plane stride)          r9  = 8*n   (row stride)
 *   r10 = A[i  ][j  ] row start           r15 = B[i  ][j  ] row start
 *   r11 = A[i-1][j  ] row start           r12 = A[i+1][j  ] row start
 *   r13 = A[i  ][j-1] row start           r14 = A[i  ][j+1] row start
 *   rax = byte offset of the current k inside the row
 *   rdi = chunk / scalar counter           ymm13 = 0.125
 */

	.text
	.p2align 4
	.globl	heat3d
	.type	heat3d, @function
heat3d:
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	pushq	%rdi			/* keep remaining tsteps on the stack */

	vbroadcastsd	.Lc125(%rip), %ymm13	/* every lane = 0.125 */

	leaq	(,%rsi,8), %r9		/* r9 = 8*n      : row stride  */
	movq	%rsi, %r8
	imulq	%rsi, %r8		/* r8 = n*n */
	leaq	(,%r8,8), %r8		/* r8 = 8*n*n    : plane stride */

	/* ---------------- time step loop ---------------- */
.Ltstep:
	/* initialise the row pointers for the first interior point (1,1,*) */
	leaq	(%rdx,%r9), %r11	/* row (0,1) = A[i-1][j] */
	leaq	(%rdx,%r8), %r13	/* row (1,0) = A[i][j-1] */
	leaq	(%r13,%r9), %r10	/* row (1,1) = A[i][j]   */
	leaq	(%r13,%r9,2), %r14	/* row (1,2) = A[i][j+1] */
	leaq	(%r10,%r8), %r12	/* row (2,1) = A[i+1][j] */
	leaq	(%rcx,%r8), %rax
	leaq	(%rax,%r9), %r15	/* row (1,1) of B        */

	movq	%rsi, %rbp
	subq	$2, %rbp		/* i counter = n-2 */

.Liloop:
	movq	%rsi, %rbx
	subq	$2, %rbx		/* j counter = n-2 */

.Ljloop:
	/* ---- k loop over 1 .. n-2 : 4 doubles per iteration ---- */
	movq	%rsi, %rdi
	subq	$2, %rdi
	shrq	$2, %rdi		/* number of 4-wide chunks */
	movq	$8, %rax		/* byte offset of k = 1 */
	testq	%rdi, %rdi
	jz	.Ltail

	.p2align 4
.Lvloop:
	vmovupd	(%r10,%rax), %ymm0	/* c        = A[i][j][k..k+3]   */
	vmovupd	-8(%r10,%rax), %ymm1	/* A[i][j][k-1 ..]              */
	vmovupd	8(%r10,%rax), %ymm2	/* A[i][j][k+1 ..]              */
	vmovupd	(%r11,%rax), %ymm3	/* A[i-1][j][k..]               */
	vmovupd	(%r12,%rax), %ymm4	/* A[i+1][j][k..]               */
	vmovupd	(%r13,%rax), %ymm5	/* A[i][j-1][k..]               */
	vmovupd	(%r14,%rax), %ymm6	/* A[i][j+1][k..]               */

	vaddpd	%ymm0, %ymm0, %ymm8	/* 2*c                          */

	vsubpd	%ymm8, %ymm4, %ymm9	/* A[i+1] - 2c                  */
	vaddpd	%ymm3, %ymm9, %ymm9	/*        + A[i-1]              */
	vmulpd	%ymm13, %ymm9, %ymm9	/* * 0.125                      */

	vsubpd	%ymm8, %ymm6, %ymm10	/* A[j+1] - 2c                  */
	vaddpd	%ymm5, %ymm10, %ymm10	/*        + A[j-1]              */
	vmulpd	%ymm13, %ymm10, %ymm10	/* * 0.125                      */

	vsubpd	%ymm8, %ymm2, %ymm11	/* A[k+1] - 2c                  */
	vaddpd	%ymm1, %ymm11, %ymm11	/*        + A[k-1]              */
	vmulpd	%ymm13, %ymm11, %ymm11	/* * 0.125                      */

	vaddpd	%ymm9, %ymm0, %ymm12	/* c                            */
	vaddpd	%ymm10, %ymm12, %ymm12	/* + t_i ...                    */
	vaddpd	%ymm11, %ymm12, %ymm12	/* + t_j ... + t_k              */

	vmovupd	%ymm12, (%r15,%rax)

	addq	$32, %rax		/* next 4 k positions */
	decq	%rdi
	jne	.Lvloop

	/* ---- scalar remainder (0 .. 3 points along k) ---- */
.Ltail:
	movq	%rsi, %rdi
	subq	$2, %rdi
	andq	$3, %rdi
	jz	.Lrowdone

.Lsloop:
	vmovsd	(%r10,%rax), %xmm0
	vmovsd	-8(%r10,%rax), %xmm1
	vmovsd	8(%r10,%rax), %xmm2
	vmovsd	(%r11,%rax), %xmm3
	vmovsd	(%r12,%rax), %xmm4
	vmovsd	(%r13,%rax), %xmm5
	vmovsd	(%r14,%rax), %xmm6

	vaddsd	%xmm0, %xmm0, %xmm8

	vsubsd	%xmm8, %xmm4, %xmm9
	vaddsd	%xmm3, %xmm9, %xmm9
	vmulsd	%xmm13, %xmm9, %xmm9

	vsubsd	%xmm8, %xmm6, %xmm10
	vaddsd	%xmm5, %xmm10, %xmm10
	vmulsd	%xmm13, %xmm10, %xmm10

	vsubsd	%xmm8, %xmm2, %xmm11
	vaddsd	%xmm1, %xmm11, %xmm11
	vmulsd	%xmm13, %xmm11, %xmm11

	vaddsd	%xmm9, %xmm0, %xmm12
	vaddsd	%xmm10, %xmm12, %xmm12
	vaddsd	%xmm11, %xmm12, %xmm12

	vmovsd	%xmm12, (%r15,%rax)

	addq	$8, %rax
	decq	%rdi
	jne	.Lsloop

.Lrowdone:
	/* next j : all rows move down by one line */
	addq	%r9, %r10
	addq	%r9, %r11
	addq	%r9, %r12
	addq	%r9, %r13
	addq	%r9, %r14
	addq	%r9, %r15
	decq	%rbx
	jne	.Ljloop

	/* from row (i, n-1) to row (i+1, 1) : two rows down */
	leaq	(%r9,%r9), %rax
	addq	%rax, %r10
	addq	%rax, %r11
	addq	%rax, %r12
	addq	%rax, %r13
	addq	%rax, %r14
	addq	%rax, %r15
	decq	%rbp
	jne	.Liloop

	/* A and B exchange their roles for the next time step */
	xchgq	%rcx, %rdx
	decq	(%rsp)
	jne	.Ltstep

	addq	$8, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	vzeroupper
	ret

	.size	heat3d, .-heat3d

	.section	.rodata
	.p2align 3
.Lc125:
	.quad	0x3fc0000000000000	/* 0.125 */

	.section	.note.GNU-stack,"",@progbits
