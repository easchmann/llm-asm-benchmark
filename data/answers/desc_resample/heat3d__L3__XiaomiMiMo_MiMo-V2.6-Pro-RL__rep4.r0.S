/*
 * heat3d(long tsteps, long n, double *A, double *B)
 *
 * System V AMD64 ABI:  rdi = tsteps, rsi = n, rdx = A, rcx = B
 *
 * Storage: A[i][j][k] lives at A + 8*((i*n + j)*n + k)  (k fastest).
 *
 * Each "sweep" does, for all 1 <= i,j,k <= n-2:
 *     dst = src + 0.125*((src(i+1)-2*src) + src(i-1))
 *                + 0.125*((src(j+1)-2*src) + src(j-1))
 *                + 0.125*((src(k+1)-2*src) + src(k-1))
 * and leaves every boundary element untouched.
 * A full heat3d step is two sweeps (A->B then B->A), so we simply run
 * 2*tsteps sweeps, swapping the source and destination pointers.
 *
 * AVX (VEX) only, no calls, no AVX-512.
 */

	.text
	.globl	heat3d
	.type	heat3d, @function
	.p2align	4
heat3d:
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	/* ymm15 = [0.125, 0.125, 0.125, 0.125] */
	vmovupd	.LC0(%rip), %ymm15

	movq	%rdx, %r12		/* r12 = current source base (A)        */
	movq	%rcx, %r13		/* r13 = current destination base (B)   */
	movq	%rsi, %r15		/* r15 = n                              */
	leaq	(%rdi,%rdi), %r14	/* r14 = number of sweeps = 2*tsteps    */

	leaq	(,%rsi,8), %r8		/* r8  = +8*n     (row stride)          */
	movq	%r8, %rcx
	negq	%rcx			/* rcx = -8*n                           */
	imulq	%rsi, %rsi		/* rsi = n*n                            */
	leaq	(,%rsi,8), %r9		/* r9  = +8*n*n   (plane stride)        */
	movq	%r9, %rdx
	negq	%rdx			/* rdx = -8*n*n                         */

	.p2align	4
.Lsweep:
	/* r11 -> src(1,1,1) , r10 -> dst(1,1,1) */
	leaq	8(%r12,%r9,1), %r11
	addq	%r8, %r11
	leaq	8(%r13,%r9,1), %r10
	addq	%r8, %r10

	movq	%r15, %rbp
	subq	$2, %rbp		/* i iterations = n-2 ( >= 1 )          */

	.p2align	4
.Li_loop:
	movq	%r15, %rax
	subq	$2, %rax		/* j iterations = n-2 ( >= 1 )          */

	.p2align	4
.Lj_loop:
	movq	%r15, %rbx
	subq	$2, %rbx		/* k iterations = n-2 ( >= 1 )          */

	cmpq	$8, %rbx
	jl	.Ltry4

	.p2align	4
.Lvec8:
	/* ---- k .. k+3  (ymm0=cur, ymm1=2*cur, ymm2=tmp, ymm3=acc) ---- */
	vmovupd	(%r11), %ymm0
	vaddpd	%ymm0, %ymm0, %ymm1		/* t = 2*cur                */
	vmovupd	8(%r11), %ymm2			/* k+1                      */
	vsubpd	%ymm1, %ymm2, %ymm2
	vaddpd	-8(%r11), %ymm2, %ymm2		/* + k-1                    */
	vmulpd	%ymm15, %ymm2, %ymm2
	vaddpd	%ymm0, %ymm2, %ymm3		/* acc = cur + 0.125*d_x    */
	vmovupd	(%r11,%r8,1), %ymm2		/* (i, j+1)                 */
	vsubpd	%ymm1, %ymm2, %ymm2
	vaddpd	(%r11,%rcx,1), %ymm2, %ymm2	/* + (i, j-1)              */
	vmulpd	%ymm15, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm3, %ymm3
	vmovupd	(%r11,%r9,1), %ymm2		/* (i+1, j)                 */
	vsubpd	%ymm1, %ymm2, %ymm2
	vaddpd	(%r11,%rdx,1), %ymm2, %ymm2	/* + (i-1, j)              */
	vmulpd	%ymm15, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm3, %ymm3
	vmovupd	%ymm3, (%r10)

	/* ---- k+4 .. k+7  (ymm4=cur, ymm5=2*cur, ymm6=tmp, ymm7=acc) -- */
	vmovupd	32(%r11), %ymm4
	vaddpd	%ymm4, %ymm4, %ymm5
	vmovupd	40(%r11), %ymm6
	vsubpd	%ymm5, %ymm6, %ymm6
	vaddpd	24(%r11), %ymm6, %ymm6
	vmulpd	%ymm15, %ymm6, %ymm6
	vaddpd	%ymm4, %ymm6, %ymm7
	vmovupd	32(%r11,%r8,1), %ymm6
	vsubpd	%ymm5, %ymm6, %ymm6
	vaddpd	32(%r11,%rcx,1), %ymm6, %ymm6
	vmulpd	%ymm15, %ymm6, %ymm6
	vaddpd	%ymm6, %ymm7, %ymm7
	vmovupd	32(%r11,%r9,1), %ymm6
	vsubpd	%ymm5, %ymm6, %ymm6
	vaddpd	32(%r11,%rdx,1), %ymm6, %ymm6
	vmulpd	%ymm15, %ymm6, %ymm6
	vaddpd	%ymm6, %ymm7, %ymm7
	vmovupd	%ymm7, 32(%r10)

	subq	$8, %rbx
	addq	$64, %r11
	addq	$64, %r10
	cmpq	$8, %rbx
	jge	.Lvec8

.Ltry4:
	cmpq	$4, %rbx
	jl	.Lscalar

	/* ---- remaining 4 doubles: reuse of the first block ---- */
	vmovupd	(%r11), %ymm0
	vaddpd	%ymm0, %ymm0, %ymm1
	vmovupd	8(%r11), %ymm2
	vsubpd	%ymm1, %ymm2, %ymm2
	vaddpd	-8(%r11), %ymm2, %ymm2
	vmulpd	%ymm15, %ymm2, %ymm2
	vaddpd	%ymm0, %ymm2, %ymm3
	vmovupd	(%r11,%r8,1), %ymm2
	vsubpd	%ymm1, %ymm2, %ymm2
	vaddpd	(%r11,%rcx,1), %ymm2, %ymm2
	vmulpd	%ymm15, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm3, %ymm3
	vmovupd	(%r11,%r9,1), %ymm2
	vsubpd	%ymm1, %ymm2, %ymm2
	vaddpd	(%r11,%rdx,1), %ymm2, %ymm2
	vmulpd	%ymm15, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm3, %ymm3
	vmovupd	%ymm3, (%r10)

	subq	$4, %rbx
	addq	$32, %r11
	addq	$32, %r10

	.p2align	4
.Lscalar:
	testq	%rbx, %rbx
	jz	.Lkend

	.p2align	4
.Lsloop:
	vmovsd	(%r11), %xmm0
	vaddsd	%xmm0, %xmm0, %xmm1
	vmovsd	8(%r11), %xmm2
	vsubsd	%xmm1, %xmm2, %xmm2
	vaddsd	-8(%r11), %xmm2, %xmm2
	vmulsd	%xmm15, %xmm2, %xmm2
	vaddsd	%xmm0, %xmm2, %xmm3
	vmovsd	(%r11,%r8,1), %xmm2
	vsubsd	%xmm1, %xmm2, %xmm2
	vaddsd	(%r11,%rcx,1), %xmm2, %xmm2
	vmulsd	%xmm15, %xmm2, %xmm2
	vaddsd	%xmm2, %xmm3, %xmm3
	vmovsd	(%r11,%r9,1), %xmm2
	vsubsd	%xmm1, %xmm2, %xmm2
	vaddsd	(%r11,%rdx,1), %xmm2, %xmm2
	vmulsd	%xmm15, %xmm2, %xmm2
	vaddsd	%xmm2, %xmm3, %xmm3
	vmovsd	%xmm3, (%r10)

	addq	$8, %r11
	addq	$8, %r10
	decq	%rbx
	jnz	.Lsloop

.Lkend:
	/* after the k loop the pointers sit on the last element of the
	   row, so +8 lands exactly on element (i, j+1, 0)              */
	addq	$16, %r11
	addq	$16, %r10
	decq	%rax
	jnz	.Lj_loop

	/* skip the j = n-1 border row and the j = 0 row of the next
	   plane: 2*n elements = 2*(8n) bytes                          */
	leaq	(%r11,%r8,2), %r11
	leaq	(%r10,%r8,2), %r10
	decq	%rbp
	jnz	.Li_loop

	/* next sweep goes in the other direction */
	movq	%r12, %rax
	movq	%r13, %r12
	movq	%rax, %r13
	decq	%r14
	jnz	.Lsweep

	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret
	.size	heat3d, .-heat3d

	.section	.rodata
	.p2align	5
.LC0:
	.double	0.125
	.double	0.125
	.double	0.125
	.double	0.125

	.section	.note.GNU-stack,"",@progbits
