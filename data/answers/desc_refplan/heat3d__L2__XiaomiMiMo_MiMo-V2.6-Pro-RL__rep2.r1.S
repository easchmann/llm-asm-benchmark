/*
 * void heat3d(long tsteps, long n, double *A, double *B)
 *
 * System V AMD64: rdi = tsteps, rsi = n, rdx = A, rcx = B
 *
 * 2*tsteps "half-steps" are executed.  After every half-step the roles of the
 * two arrays are swapped, so half-step 1 writes B, half-step 2 writes A, ...
 * Only interior points (1 <= i,j,k <= n-2) are written; the boundaries of both
 * arrays are never touched.
 *
 * Register use:
 *   rdx  = current source array base
 *   rcx  = destination - source (byte offset)
 *   rdi  = remaining half-steps
 *   rsi  = n
 *   r15  =  8*n*n  (i+1)      rbp = -8*n*n  (i-1)
 *   r13  =  8*n    (j+1)      r12 = -8*n    (j-1)
 *   r8   = i counter (n-2 .. 1), r9 = j counter, r10 = remaining k's
 *   rax  = pointer to the current source element (i,j,k)
 *   ymm15 = 0.125 broadcast
 *
 * interior point (i,j,k):  res = c + 0.125 * ((d_i + d_j) + d_k),
 *   d_i = (A[i+1,j,k] - (c + c)) + A[i-1,j,k]   (likewise for j and k)
 */

	.text
	.globl	heat3d
	.type	heat3d, @function

heat3d:
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r15

	testq	%rdi, %rdi
	jz	.Lexit

	vbroadcastsd	.Lc125(%rip), %ymm15

	addq	%rdi, %rdi			/* rdi = 2 * tsteps half-steps */

	movq	%rsi, %r15
	imulq	%rsi, %r15
	shlq	$3, %r15			/* r15 =  8*n*n : (i+1,j,k) */
	movq	%r15, %rbp
	negq	%rbp				/* rbp = -8*n*n : (i-1,j,k) */

	movq	%rsi, %r13			/* 8*n : (i,j+1,k) */
	shlq	$3, %r13
	movq	%r13, %r12
	negq	%r12				/* r12 = -8*n   : (i,j-1,k) */

	subq	%rdx, %rcx			/* rcx = dst - src */

.Lhalf:
	leaq	-2(%rsi), %r8			/* i = n-2 .. 1 */
	movq	%rdx, %rax
	addq	%r15, %rax
	addq	%r13, %rax
	addq	$8, %rax			/* rax -> src[1][1][1] */

.Li:
	leaq	-2(%rsi), %r9			/* j = n-2 .. 1 */
.Lj:
	leaq	-2(%rsi), %r10			/* remaining k's = n-2 */
	cmpq	$4, %r10
	jb	.Lscalar

	.p2align 4
.Lvec:
	vmovupd	(%rax), %ymm0			/* c */
	vaddpd	%ymm0, %ymm0, %ymm1		/* 2*c */
	vmovupd	(%rax,%r15,1), %ymm2		/* i+1 */
	vsubpd	%ymm1, %ymm2, %ymm2		/* i+1 - 2c */
	vmovupd	(%rax,%rbp,1), %ymm3		/* i-1 */
	vaddpd	%ymm3, %ymm2, %ymm2		/* d_i */
	vmovupd	(%rax,%r13,1), %ymm3		/* j+1 */
	vsubpd	%ymm1, %ymm3, %ymm3		/* j+1 - 2c */
	vmovupd	(%rax,%r12,1), %ymm4		/* j-1 */
	vaddpd	%ymm4, %ymm3, %ymm3		/* d_j */
	vmovupd	8(%rax), %ymm4			/* k+1 */
	vsubpd	%ymm1, %ymm4, %ymm4		/* k+1 - 2c */
	vmovupd	-8(%rax), %ymm5			/* k-1 */
	vaddpd	%ymm5, %ymm4, %ymm4		/* d_k */
	vaddpd	%ymm3, %ymm2, %ymm2		/* d_i + d_j */
	vaddpd	%ymm4, %ymm2, %ymm2		/* ... + d_k */
	vmulpd	%ymm15, %ymm2, %ymm2		/* 0.125 * sum */
	vaddpd	%ymm0, %ymm2, %ymm2		/* c + ... */
	vmovupd	%ymm2, (%rax,%rcx,1)		/* dst */
	addq	$32, %rax			/* next 4 k's */
	subq	$4, %r10
	cmpq	$4, %r10
	jae	.Lvec

.Lscalar:
	testq	%r10, %r10
	jz	.Lkdone

	.p2align 4
.Lscal:
	vmovsd	(%rax), %xmm0			/* c */
	vaddsd	%xmm0, %xmm0, %xmm1		/* 2*c */
	vmovsd	(%rax,%r15,1), %xmm2
	vsubsd	%xmm1, %xmm2, %xmm2
	vmovsd	(%rax,%rbp,1), %xmm3
	vaddsd	%xmm3, %xmm2, %xmm2		/* d_i */
	vmovsd	(%rax,%r13,1), %xmm3
	vsubsd	%xmm1, %xmm3, %xmm3
	vmovsd	(%rax,%r12,1), %xmm4
	vaddsd	%xmm4, %xmm3, %xmm3		/* d_j */
	vmovsd	8(%rax), %xmm4
	vsubsd	%xmm1, %xmm4, %xmm4
	vmovsd	-8(%rax), %xmm5
	vaddsd	%xmm5, %xmm4, %xmm4		/* d_k */
	vaddsd	%xmm3, %xmm2, %xmm2		/* d_i + d_j */
	vaddsd	%xmm4, %xmm2, %xmm2		/* ... + d_k */
	vmulsd	%xmm15, %xmm2, %xmm2		/* 0.125 * sum */
	vaddsd	%xmm0, %xmm2, %xmm2		/* c + ... */
	vmovsd	%xmm2, (%rax,%rcx,1)		/* dst */
	addq	$8, %rax
	decq	%r10
	jnz	.Lscal

.Lkdone:
	addq	$16, %rax			/* [i][j][n-1] + 16 = [i][j+1][1] */
	decq	%r9
	jnz	.Lj
	leaq	(%rax,%r13,2), %rax		/* [i][n-1][1] + 16n = [i+1][1][1] */
	decq	%r8
	jnz	.Li

	addq	%rcx, %rdx			/* new source = old destination */
	negq	%rcx
	decq	%rdi
	jnz	.Lhalf

.Lexit:
	vzeroupper
	popq	%r15
	popq	%r13
	popq	%r12
	popq	%rbp
	ret

	.size	heat3d, .-heat3d

	.section	.rodata
	.align	8
.Lc125:
	.double	0.125

	.section	.note.GNU-stack,"",@progbits
