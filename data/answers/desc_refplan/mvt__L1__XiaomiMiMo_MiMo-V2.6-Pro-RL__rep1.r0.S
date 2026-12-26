/*
 * void mvt(long n, double *x1, double *x2,
 *          const double *y_1, const double *y_2, const double *A);
 *
 * A: n x n, row-major, A[i*n + j] = A[i][j]
 * x1[i] += sum_j A[i][j] * y_1[j]        (row products)
 * x2[i] += sum_j A[j][i] * y_2[j]        (column products)
 *
 * System V AMD64: rdi=n, rsi=x1, rdx=x2, rcx=y_1, r8=y_2, r9=A
 * Only caller-saved registers are used, no stack frame, no calls.
 *
 * One pass over A, row by row: for row i the vector dot product with y_1 is
 * accumulated in ymm2 while the same loaded row is multiplied by the
 * broadcast of y_2[i] and accumulated into x2.
 *
 * Note relative to the plan: the vector dot accumulator ymm2 is reduced to a
 * scalar first (as planned), and the scalar tail sum is kept in xmm0 instead
 * of back in ymm2.  Reason: VEX-encoded scalar SIMD ops (vaddsd/vmulsd/...)
 * zero the destination's bits (MAXVL-1:64), i.e. they would destroy lanes
 * 1..3 of a 256-bit accumulator.  Using xmm0's lane 0 avoids that.
 */

	.text
	.p2align 4,,15
	.globl	mvt
	.type	mvt, @function

mvt:
	xorq	%r10, %r10			/* r10 = i = 0           */
	movq	%rdi, %rax
	andq	$-4, %rax			/* rax = n & -4          */

.Lrow:
	cmpq	%rdi, %r10
	jge	.Ldone				/* all rows processed    */

	vxorps		%ymm2, %ymm2, %ymm2	/* dot accumulator = 0   */
	vbroadcastsd	(%r8, %r10, 8), %ymm3	/* ymm3 = y_2[i]         */

	xorq	%r11, %r11			/* r11 = j = 0           */
	cmpq	%rax, %r11
	jge	.Lreduce			/* no full vector piece  */

	.p2align 4
.Lvec:						/* j = 0,4,8,... < n&-4  */
	vmovupd		(%r9, %r11, 8), %ymm4	/* A[i][j..j+3]          */
	vmulpd		(%rcx, %r11, 8), %ymm4, %ymm5	/* * y_1[j..]    */
	vaddpd		%ymm5, %ymm2, %ymm2	/* accumulate dot        */
	vmulpd		%ymm3, %ymm4, %ymm5	/* * y_2[i]              */
	vaddpd		(%rdx, %r11, 8), %ymm5, %ymm5	/* + x2[j..]     */
	vmovupd		%ymm5, (%rdx, %r11, 8)	/* store x2[j..j+3]      */
	addq		$4, %r11
	cmpq		%rax, %r11
	jl		.Lvec

.Lreduce:	/* reduce ymm2 = [a0 a1 a2 a3] to scalar in xmm0.lane0 */
	vextractf128	$1, %ymm2, %xmm0	/* xmm0 = [a2 a3]        */
	vaddpd		%xmm2, %xmm0, %xmm0	/* [a0+a2, a1+a3]        */
	vpermilpd	$1, %xmm0, %xmm2	/* [a1+a3, a0+a2]        */
	vaddsd		%xmm2, %xmm0, %xmm0	/* total of 4 lanes      */

	cmpq	%rdi, %r11
	jge	.Lrow_end			/* no scalar tail        */

	.p2align 4
.Ltail:						/* j = n&-4 .. n-1       */
	vmovsd		(%r9, %r11, 8), %xmm2	/* t = A[i][j]           */
	vmulsd		(%rcx, %r11, 8), %xmm2, %xmm4	/* t * y_1[j]    */
	vaddsd		%xmm4, %xmm0, %xmm0	/* sum += it             */
	vmulsd		%xmm3, %xmm2, %xmm5	/* t * y_2[i]            */
	vaddsd		(%rdx, %r11, 8), %xmm5, %xmm5	/* x2[j] + t*y2i */
	vmovsd		%xmm5, (%rdx, %r11, 8)
	addq		$1, %r11
	cmpq		%rdi, %r11
	jl		.Ltail

.Lrow_end:
	vaddsd		(%rsi, %r10, 8), %xmm0, %xmm2	/* x1[i] + sum  */
	vmovsd		%xmm2, (%rsi, %r10, 8)

	leaq	(%r9, %rdi, 8), %r9		/* next row: += 8*n     */
	incq	%r10				/* i++                  */
	jmp	.Lrow

.Ldone:
	vzeroupper
	ret

	.size	mvt, .-mvt
