/*
 * void heat3d(long tsteps, long n, double *A, double *B);
 *
 * System V AMD64 ABI (Linux) : rdi = tsteps, rsi = n, rdx = A, rcx = B
 *
 * Grid layout: element (i,j,k) is at ((i*n + j)*n + k), k runs fastest.
 *
 * Stack frame layout (offsets from %rsp):
 *   0x00  row   stride  = 8*n
 *   0x08  plane stride  = 8*n*n
 *   0x10  n-2                     (interior extent per row / per plane)
 *   0x18  (n-2)/4                 AVX chunks per row
 *   0x20  (n-2)%4                 scalar tail per row
 *   0x28  tsteps counter
 *   0x30  source base pointer of the current sweep
 *   0x38  destination base pointer of the current sweep
 *   0x40  sweep counter (2 sweeps per time step)
 *   0x48  pointer to src (i, j=1, k=1) of the current i
 *   0x50  pointer to dst (i, j=1, k=1) of the current i
 *   0x68  A base
 *   0x70  B base
 *
 * Inner loop (vector, 4 doubles at once), rax = &X[i][j][k], rcx = &Y[i][j][k]:
 *   c  = X[k]
 *   t1 = 0.125 * ((X(  i+1) - 2*c) + X(i-1))
 *   t2 = 0.125 * ((X(j+1  ) - 2*c) + X(j-1))
 *   t3 = 0.125 * ((X(   k+1) - 2*c) + X(k-1))
 *   Y[k] = ((t1 + t2) + t3) + c
 * The same op order as the C reference (so results match bit-for-bit).
 */

	.text
	.globl	heat3d
	.type	heat3d,@function
heat3d:
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	subq	$0x80, %rsp

	/* ---- set up strides and loop counts ---- */
	movq	%rdx, 0x68(%rsp)		/* A base */
	movq	%rcx, 0x70(%rsp)		/* B base */

	movq	%rsi, %rax
	shlq	$3, %rax			/* 8*n */
	movq	%rax, 0x00(%rsp)		/* row stride */
	imulq	%rsi, %rax			/* 8*n*n */
	movq	%rax, 0x08(%rsp)		/* plane stride */

	leaq	-2(%rsi), %rax			/* n-2 (>= 1 since n >= 3) */
	movq	%rax, 0x10(%rsp)
	movq	%rax, %rdx
	shrq	$2, %rdx			/* vectors per row */
	movq	%rdx, 0x18(%rsp)
	andq	$3, %rax			/* scalar tail per row */
	movq	%rax, 0x20(%rsp)

	movq	%rdi, 0x28(%rsp)		/* tsteps */
	testq	%rdi, %rdi
	jz	.Ldone

	vmovupd	.Lc125(%rip), %ymm7		/* ymm7 = {0.125,0.125,0.125,0.125} */

	/* ================= time step loop ================= */
.Ltstep:
	movq	0x68(%rsp), %rax
	movq	0x70(%rsp), %rdx
	movq	%rax, 0x30(%rsp)		/* sweep 1 source = A */
	movq	%rdx, 0x38(%rsp)		/* sweep 1 dest   = B */
	movq	$2, 0x40(%rsp)			/* two sweeps per time step */

	/* ================= sweep loop ================= */
.Lsweep:
	movq	0x08(%rsp), %r8			/* plane stride        */
	movq	%r8, %r9
	negq	%r9				/* -plane stride       */
	movq	0x00(%rsp), %r10		/* row stride          */
	movq	%r10, %r11
	negq	%r11				/* -row stride         */

	/* pointer to element (i=1, j=1, k=1) of source / destination */
	movq	0x30(%rsp), %rax
	addq	%r8, %rax
	addq	%r10, %rax
	addq	$8, %rax
	movq	%rax, 0x48(%rsp)

	movq	0x38(%rsp), %rax
	addq	%r8, %rax
	addq	%r10, %rax
	addq	$8, %rax
	movq	%rax, 0x50(%rsp)

	movq	0x10(%rsp), %r12		/* i counter = n-2 */
.Li:
	movq	0x48(%rsp), %rbx		/* src ptr of (i, j, 1)  */
	movq	0x50(%rsp), %rbp		/* dst ptr of (i, j, 1)  */
	movq	0x10(%rsp), %r13		/* j counter = n-2 */

.Lj:
	movq	%rbx, %rax
	movq	%rbp, %rcx
	movq	0x18(%rsp), %rdi		/* vector chunk counter  */
	movq	0x20(%rsp), %rsi		/* scalar tail counter   */
	testq	%rdi, %rdi
	je	.Ltail

	/* ---------- vector part: 4 doubles (k, k+1, k+2, k+3) ---------- */
.Lvloop:
	vmovupd	(%rax), %ymm0			/* c = X(i,j,k..k+3)      */
	vaddpd	%ymm0, %ymm0, %ymm1		/* 2*c                    */
	vmovupd	(%rax,%r8), %ymm2		/* X(i+1,j,k..)           */
	vsubpd	%ymm1, %ymm2, %ymm2		/* ... - 2c               */
	vmovupd	(%rax,%r9), %ymm3		/* X(i-1,j,k..)           */
	vaddpd	%ymm3, %ymm2, %ymm2		/* ... + X(i-1)           */
	vmovupd	(%rax,%r10), %ymm3		/* X(i,j+1,k..)           */
	vsubpd	%ymm1, %ymm3, %ymm3		/* ... - 2c               */
	vmovupd	(%rax,%r11), %ymm4		/* X(i,j-1,k..)           */
	vaddpd	%ymm4, %ymm3, %ymm3		/* ... + X(j-1)           */
	vmovupd	8(%rax), %ymm4			/* X(i,j,k+1..k+4)        */
	vsubpd	%ymm1, %ymm4, %ymm4		/* ... - 2c               */
	vmovupd	-8(%rax), %ymm5			/* X(i,j,k-1..k+2)        */
	vaddpd	%ymm5, %ymm4, %ymm4		/* ... + X(k-1)           */
	vmovupd	%ymm2, %ymm6			/* keep the i-part        */
	vmulpd	%ymm7, %ymm2, %ymm2		/* t1 = 0.125 * (...)     */
	vmulpd	%ymm7, %ymm3, %ymm3		/* t2 = 0.125 * (...)     */
	vaddpd	%ymm3, %ymm2, %ymm2		/* t1 + t2                */
	vmulpd	%ymm7, %ymm4, %ymm4		/* t3 = 0.125 * (...)     */
	vaddpd	%ymm4, %ymm2, %ymm2		/* (t1 + t2) + t3         */
	vaddpd	%ymm0, %ymm2, %ymm2		/* + c                    */
	vmovupd	%ymm2, (%rcx)
	addq	$32, %rax
	addq	$32, %rcx
	decq	%rdi
	jnz	.Lvloop

	/* ---------- scalar tail: remaining 0..3 elements ---------- */
.Ltail:
	testq	%rsi, %rsi
	je	.Ljnext

.Ltloop:
	vmovsd	(%rax), %xmm0			/* c                 */
	vaddsd	%xmm0, %xmm0, %xmm1		/* 2*c               */
	vmovsd	(%rax,%r8), %xmm2		/* X(i+1,j,k)        */
	vsubsd	%xmm1, %xmm2, %xmm2
	vmovsd	(%rax,%r9), %xmm3		/* X(i-1,j,k)        */
	vaddsd	%xmm3, %xmm2, %xmm2
	vmovsd	(%rax,%r10), %xmm3		/* X(i,j+1,k)        */
	vsubsd	%xmm1, %xmm3, %xmm3
	vmovsd	(%rax,%r11), %xmm4		/* X(i,j-1,k)        */
	vaddsd	%xmm4, %xmm3, %xmm3
	vmovsd	8(%rax), %xmm4			/* X(i,j,k+1)        */
	vsubsd	%xmm1, %xmm4, %xmm4
	vmovsd	-8(%rax), %xmm5			/* X(i,j,k-1)        */
	vaddsd	%xmm5, %xmm4, %xmm4
	vmulsd	%xmm7, %xmm2, %xmm2		/* t1                */
	vmulsd	%xmm7, %xmm3, %xmm3		/* t2                */
	vaddsd	%xmm3, %xmm2, %xmm2		/* t1 + t2           */
	vmulsd	%xmm7, %xmm4, %xmm4		/* t3                */
	vaddsd	%xmm4, %xmm2, %xmm2		/* (t1 + t2) + t3    */
	vaddsd	%xmm0, %xmm2, %xmm2		/* + c               */
	vmovsd	%xmm2, (%rcx)
	addq	$8, %rax
	addq	$8, %rcx
	decq	%rsi
	jnz	.Ltloop

.Ljnext:
	addq	%r10, %rbx			/* next row of source      */
	addq	%r10, %rbp			/* next row of destination */
	decq	%r13
	jnz	.Lj

	addq	%r8, 0x48(%rsp)			/* next plane (i -> i+1)   */
	addq	%r8, 0x50(%rsp)
	decq	%r12
	jnz	.Li

	/* ------- swap roles of A and B for the second sweep ------- */
	movq	0x30(%rsp), %rax
	movq	0x38(%rsp), %rdx
	movq	%rdx, 0x30(%rsp)
	movq	%rax, 0x38(%rsp)
	decq	0x40(%rsp)
	jnz	.Lsweep

	decq	0x28(%rsp)
	jnz	.Ltstep

.Ldone:
	addq	$0x80, %rsp
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret
	.size	heat3d, .-heat3d

	.section	.rodata
	.p2align	5
.Lc125:
	.double	0.125
	.double	0.125
	.double	0.125
	.double	0.125

	.section	.note.GNU-stack,"",@progbits
