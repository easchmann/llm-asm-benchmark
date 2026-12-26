/*
 * heat3d(long tsteps, long n, double *A, double *B)
 *
 * A and B are n x n x n arrays, element (i,j,k) stored at (i*n + j)*n + k.
 *
 *   for t = 1 .. tsteps:
 *       B[i,j,k] = A[i,j,k] + 0.125*( (A[i-1,j,k] - 2*A[i,j,k] + A[i+1,j,k])
 *                                    +(A[i,j-1,k] - 2*A[i,j,k] + A[i,j+1,k])
 *                                    +(A[i,j,k-1] - 2*A[i,j,k] + A[i,j,k+1]) )
 *       A[i,j,k] = B[i,j,k] + 0.125*( ... same stencil on B ... )
 *
 * Only 1 <= i,j,k <= n-2 are written, so each full time step consists of two
 * sweeps (A -> B, then B -> A).  The whole run is therefore 2*tsteps sweeps
 * with the source/destination roles alternating, which keeps one single copy
 * of the loop nest.
 *
 * Registers while the sweeps run:
 *   r15 = n                      r13 = 8*n     (row stride)
 *   r14 = 8*n*n (plane stride)   r12 = remaining sweep count
 *   rdx = delta = source base - destination base
 *   rdi = base of the array currently used as destination
 *   ymm12 = 0.125
 *   r9 = (i,0,0) of dst, r8 = (i,j,0) of dst, r10 = (i,j,k) of dst
 *   rbx / rbp = i / j counters, rsi = k elements left, rax, rcx = scratch
 *
 * Requirements: GNU assembler, AT&T syntax, x86-64 SysV ABI, AVX2.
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

	/* rdi = tsteps, rsi = n, rdx = A, rcx = B (only qwords, ymm regs are
	   scratch) */

	testq	%rdi, %rdi		/* tsteps <= 0: nothing to do */
	jle	.Lret
	cmpq	$3, %rsi		/* need n >= 3 */
	jl	.Lret

	/* ymm12 <- 0.125 (4 lanes) */
	movabsq	$0x3FC0000000000000, %rax	/* IEEE754 bits of 0.125 */
	movq	%rax, %xmm12
	vbroadcastsd	%xmm12, %ymm12

	movq	%rsi, %r15		/* r15 = n */
	leaq	(,%rsi,8), %r13		/* r13 = 8*n   : row stride */
	imulq	%rsi, %rsi		/* rsi = n*n */
	leaq	(,%rsi,8), %r14		/* r14 = 8*n*n : plane stride */

	leaq	(%rdi,%rdi), %r12	/* r12 = 2*tsteps sweeps */
	movq	%rcx, %rdi		/* rdi = destination base (B) */
	subq	%rcx, %rdx		/* rdx = A - B = src - dst */

	.p2align	4
.Lsweep:
	leaq	(%rdi,%r14,1), %r9	/* r9 = (1,0,0) of dst */
	leaq	-2(%r15), %rbx		/* i = 1 .. n-2 */
	.p2align	4
.Li:
	movq	%r9, %r8		/* r8 = (i,0,0) of dst */
	leaq	-2(%r15), %rbp		/* j = 1 .. n-2 */
	.p2align	4
.Lj:
	addq	%r13, %r8		/* r8 = (i,j,0) of dst */
	leaq	8(%r8), %r10		/* r10 = (i,j,1) of dst */
	leaq	-2(%r15), %rsi		/* k = 1 .. n-2 */

	cmpq	$4, %rsi
	jl	.Lk_scalar

	/* ---- vector loop: 4 interior points (k .. k+3) per pass ---- */
	.p2align	4
.Lk_vec:
	leaq	(%r10,%rdx,1), %rax	/* rax = (i,j,k) of src */

	vmovupd	(%rax), %ymm0		/* A[i][j][k]            k..k+3   */
	vmovupd	-8(%rax), %ymm5		/* A[i][j][k-1]          k-1..k+2 */
	vmovupd	8(%rax), %ymm6		/* A[i][j][k+1]          k+1..k+4 */
	vmovupd	(%rax,%r14,1), %ymm2	/* A[i+1][j][k]                 */
	vmovupd	(%rax,%r13,1), %ymm4	/* A[i][j+1][k]                 */
	leaq	(%rax), %rcx
	subq	%r14, %rcx
	vmovupd	(%rcx), %ymm1		/* A[i-1][j][k]                 */
	leaq	(%rax), %rcx
	subq	%r13, %rcx
	vmovupd	(%rcx), %ymm3		/* A[i][j-1][k]                 */

	vaddpd	%ymm0, %ymm0, %ymm7	/* 2*A[i][j][k] */
	vsubpd	%ymm7, %ymm1, %ymm1
	vaddpd	%ymm2, %ymm1, %ymm1	/* second difference along i */
	vsubpd	%ymm7, %ymm3, %ymm3
	vaddpd	%ymm4, %ymm3, %ymm3	/* along j */
	vsubpd	%ymm7, %ymm5, %ymm5
	vaddpd	%ymm6, %ymm5, %ymm5	/* along k */
	vaddpd	%ymm3, %ymm1, %ymm1	/* (d2i + d2j) */
	vaddpd	%ymm5, %ymm1, %ymm1	/* + d2k */
	vmulpd	%ymm12, %ymm1, %ymm1	/* 0.125 * ... */
	vaddpd	%ymm0, %ymm1, %ymm1	/* + A[i][j][k] */
	vmovupd	%ymm1, (%r10)

	addq	$32, %r10
	subq	$4, %rsi
	cmpq	$4, %rsi
	jge	.Lk_vec

	/* ---- scalar tail: 0 to 3 remaining interior points ---- */
.Lk_scalar:
	testq	%rsi, %rsi
	jle	.Lk_done
	.p2align	4
.Lk_scalar_loop:
	leaq	(%r10,%rdx,1), %rax

	vmovsd	(%rax), %xmm0		/* A[i][j][k]   */
	vmovsd	-8(%rax), %xmm5		/* A[i][j][k-1] */
	vmovsd	8(%rax), %xmm6		/* A[i][j][k+1] */
	vmovsd	(%rax,%r14,1), %xmm2	/* A[i+1][j][k] */
	vmovsd	(%rax,%r13,1), %xmm4	/* A[i][j+1][k] */
	leaq	(%rax), %rcx
	subq	%r14, %rcx
	vmovsd	(%rcx), %xmm1		/* A[i-1][j][k] */
	leaq	(%rax), %rcx
	subq	%r13, %rcx
	vmovsd	(%rcx), %xmm3		/* A[i][j-1][k] */

	vaddsd	%xmm0, %xmm0, %xmm7
	vsubsd	%xmm7, %xmm1, %xmm1
	vaddsd	%xmm2, %xmm1, %xmm1
	vsubsd	%xmm7, %xmm3, %xmm3
	vaddsd	%xmm4, %xmm3, %xmm3
	vsubsd	%xmm7, %xmm5, %xmm5
	vaddsd	%xmm6, %xmm5, %xmm5
	vaddsd	%xmm3, %xmm1, %xmm1
	vaddsd	%xmm5, %xmm1, %xmm1
	vmulsd	%xmm12, %xmm1, %xmm1
	vaddsd	%xmm0, %xmm1, %xmm1
	vmovsd	%xmm1, (%r10)

	addq	$8, %r10
	decq	%rsi
	jnz	.Lk_scalar_loop

.Lk_done:
	decq	%rbp
	jnz	.Lj			/* next j */
	addq	%r14, %r9		/* next i plane */
	decq	%rbx
	jnz	.Li

	/* next sweep: source and destination swap roles */
	addq	%rdx, %rdi		/* new destination = old source */
	negq	%rdx			/* delta flips sign */
	decq	%r12
	jnz	.Lsweep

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
