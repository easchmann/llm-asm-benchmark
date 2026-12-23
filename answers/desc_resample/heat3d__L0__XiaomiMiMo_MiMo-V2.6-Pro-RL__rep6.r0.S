/*  void heat3d(long tsteps, long n, double *A, double *B)
 *
 *  Element (i,j,k) of an n x n x n array lives at byte offset
 *      i*(8*n*n) + j*(8*n) + k*8
 *
 *  inner element update (C, exactly reproduced bit for bit):
 *      B(i,j,k) = 0.125*(A(i+1)-2*A(i)+A(i-1))
 *               + 0.125*(A(j+1)-2*A(j)+A(j-1))
 *               + 0.125*(A(k+1)-2*A(k)+A(k-1)) + A(i,j,k)
 *
 *  All interior points 1..n-2 are updated; the boundaries are untouched.
 *  Every time step consists of two identical passes (A->B then B->A), so the
 *  whole computation is a loop of 2*tsteps passes over one piece of code with
 *  the source/destination registers swapped between passes.
 *
 *  AVX (4 doubles per register), 256 bit, no FMA (keeps the FP operations in
 *  the same order as the C source, so results are bit identical).
 *
 *  Register map
 *    r12 = source array base        r13 = destination array base
 *    r14 = remaining passes         r15 = n-2      (interior extent)
 *    rbx = row stride  8*n          rbp = i-loop counter
 *    rdi = j-loop counter           rcx = k-loop counter
 *    rax = k (element index in a row)
 *    r8  = src(i-1, j, 0)           r9  = src(i  , j, 0)   (centre row)
 *    r10 = src(i+1, j, 0)           r11 = dst(i  , j, 0)
 *    rdx = src(i  , j+1, 0)         rsi = src(i  , j-1, 0)
 *    ymm14 = 0.125 x 4              ymm15 = -2.0 x 4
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

	/* nothing to do for tsteps < 1 or n < 3 */
	cmpq	$1, %rdi
	jl	.Lret
	cmpq	$3, %rsi
	jl	.Lret

	movq	%rdx, %r12		/* source      (A) */
	movq	%rcx, %r13		/* destination (B) */
	leaq	(%rdi,%rdi), %r14	/* pass counter = 2 * tsteps */
	leaq	-2(%rsi), %r15		/* n - 2 */
	leaq	(,%rsi,8), %rbx		/* row stride = 8 * n */

	vmovapd	.LC0125(%rip), %ymm14
	vmovapd	.LCM2(%rip), %ymm15

	.p2align 4
.Lpass:
	/* set up row pointers for i = 1, j = 1 */
	movq	%r15, %rax
	addq	$2, %rax		/* rax = n */
	imulq	%rbx, %rax		/* rax = 8*n*n = plane stride */
	leaq	(%r12,%rbx), %r8	/* src(0,1,0)  == (i-1) row */
	leaq	(%rax,%rbx), %rdx	/* tmp = plane stride + row stride */
	leaq	(%r12,%rdx), %r9	/* src(1,1,0)  == (i)   row */
	leaq	(%r9,%rax), %r10	/* src(2,1,0)  == (i+1) row */
	leaq	(%r13,%rdx), %r11	/* dst(1,1,0) */

	movq	%r15, %rbp		/* i = 1 .. n-2 */
	.p2align 4
.Li:
	movq	%r15, %rdi		/* j = 1 .. n-2 */

	.p2align 4
.Lj:
	leaq	(%r9,%rbx), %rdx	/* src(i, j+1, 0) */
	movq	%r9, %rsi
	subq	%rbx, %rsi		/* src(i, j-1, 0) */

	movq	%r15, %rcx
	shrq	$2, %rcx		/* 4-wide groups */
	movq	$1, %rax		/* k starts at 1 */
	testq	%rcx, %rcx
	je	.Ltail_begin

	/* ---------------- vector part (k, k+1, k+2, k+3) --------------- */
	.p2align 4
.Lvec:
	vmovupd	(%r9,%rax,8), %ymm0		/* c   */
	vmovupd	(%r10,%rax,8), %ymm1		/* i+1 */
	vmovupd	(%r8,%rax,8), %ymm2		/* i-1 */
	vmovupd	(%rdx,%rax,8), %ymm3		/* j+1 */
	vmovupd	(%rsi,%rax,8), %ymm4		/* j-1 */
	vmovupd	8(%r9,%rax,8), %ymm5		/* k+1 */
	vmovupd	-8(%r9,%rax,8), %ymm6		/* k-1 */

	vmulpd	%ymm15, %ymm0, %ymm7		/* -2*c */

	vsubpd	%ymm7, %ymm1, %ymm8
	vaddpd	%ymm2, %ymm8, %ymm8		/* A(i+1)-2c+A(i-1) */
	vsubpd	%ymm7, %ymm3, %ymm9
	vaddpd	%ymm4, %ymm9, %ymm9		/* A(j+1)-2c+A(j-1) */
	vsubpd	%ymm7, %ymm5, %ymm10
	vaddpd	%ymm6, %ymm10, %ymm10		/* A(k+1)-2c+A(k-1) */

	vmulpd	%ymm14, %ymm8, %ymm8		/* * 0.125 */
	vmulpd	%ymm14, %ymm9, %ymm9
	vmulpd	%ymm14, %ymm10, %ymm10

	vaddpd	%ymm9, %ymm8, %ymm8		/* t1 + t2 */
	vaddpd	%ymm10, %ymm8, %ymm8		/* + t3    */
	vaddpd	%ymm0, %ymm8, %ymm8		/* + c     */

	vmovupd	%ymm8, (%r11,%rax,8)

	addq	$4, %rax
	decq	%rcx
	jne	.Lvec

	/* ------------- scalar tail ((n-2) & 3 elements) ---------------- */
.Ltail_begin:
	movq	%r15, %rcx
	andq	$3, %rcx
	je	.Lrow_done

	.p2align 4
.Lscal:
	vmovsd	(%r9,%rax,8), %xmm0
	vmovsd	(%r10,%rax,8), %xmm1
	vmovsd	(%r8,%rax,8), %xmm2
	vmovsd	(%rdx,%rax,8), %xmm3
	vmovsd	(%rsi,%rax,8), %xmm4
	vmovsd	8(%r9,%rax,8), %xmm5
	vmovsd	-8(%r9,%rax,8), %xmm6

	vmulsd	%xmm15, %xmm0, %xmm7		/* -2*c (xmm15 lane 0) */

	vsubsd	%xmm7, %xmm1, %xmm8
	vaddsd	%xmm2, %xmm8, %xmm8
	vsubsd	%xmm7, %xmm3, %xmm9
	vaddsd	%xmm4, %xmm9, %xmm9
	vsubsd	%xmm7, %xmm5, %xmm10
	vaddsd	%xmm6, %xmm10, %xmm10

	vmulsd	%xmm14, %xmm8, %xmm8		/* * 0.125 (xmm14 lane 0) */
	vmulsd	%xmm14, %xmm9, %xmm9
	vmulsd	%xmm14, %xmm10, %xmm10

	vaddsd	%xmm9, %xmm8, %xmm8
	vaddsd	%xmm10, %xmm8, %xmm8
	vaddsd	%xmm0, %xmm8, %xmm8

	vmovsd	%xmm8, (%r11,%rax,8)

	incq	%rax
	decq	%rcx
	jne	.Lscal

.Lrow_done:
	/* next row */
	addq	%rbx, %r8
	addq	%rbx, %r9
	addq	%rbx, %r10
	addq	%rbx, %r11

	decq	%rdi
	jne	.Lj

	/* rows advanced by (n-2)*stride; make it a full plane: + 2*stride */
	leaq	(%r8,%rbx,2), %r8
	leaq	(%r9,%rbx,2), %r9
	leaq	(%r10,%rbx,2), %r10
	leaq	(%r11,%rbx,2), %r11

	decq	%rbp
	jne	.Li

	/* pass finished: swap source and destination */
	xchgq	%r12, %r13
	decq	%r14
	jne	.Lpass

.Lret:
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
	.align	32
.LC0125:
	.double	0.125, 0.125, 0.125, 0.125
.LCM2:
	.double	-2.0, -2.0, -2.0, -2.0

	.section	.note.GNU-stack,"",@progbits
