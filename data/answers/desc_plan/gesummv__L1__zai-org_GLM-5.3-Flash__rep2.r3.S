/*
 * gesummv — x86-64 SysV, GNU as (AT&T syntax)
 *
 * void gesummv(long n, double alpha, double beta,
 *              const double *A, const double *B,
 *              double *tmp, const double *x, double *y)
 *
 * Per row i:
 *   tmp[i] = sum_j A[i][j] * x[j]
 *   y[i]   = alpha * tmp[i] + beta * (sum_j B[i][j] * x[j])
 *
 * Uses AVX 256-bit ops for the main loop, scalar ops for the tail,
 * no FMA, no AVX-512, no calls.
 *
 * Horizontal reduction — important VEX semantics detail:
 * VHADDPD (256-bit) does its horizontal add *within each 128-bit
 * lane*, never across the two 128-bit halves.  With all three
 * operands equal to ymm0 = {d0,d1,d2,d3} (lanes low to high):
 *
 *   vhaddpd ymm0, ymm0, ymm0 ;  ymm0 = {d0+d1, d0+d1, d2+d3, d2+d3}
 *
 * i.e. the same pair sums are duplicated, so a *second* vhaddpd on
 * the same register would give 2*(d0+d1) — NOT the total sum.  (This
 * was the bug in the plan.)  Instead: extract the upper 128-bit half
 * ({d2+d3, d2+d3}) and add its low double into the low double of the
 * lower half:
 *
 *   vextractf128 xmm2, ymm0, 1   ; xmm2 = {d2+d3, d2+d3}
 *   vaddsd       xmm0, xmm0, xmm2 ; lane0 = (d0+d1) + (d2+d3) = total
 */

	.text
	.globl gesummv
	.type  gesummv, @function
gesummv:
	/* Integer args: n=rdi  A=rsi  B=rdx  tmp=rcx  x=r8  y=r9
	   FP args:           alpha=xmm0  beta=xmm1                     */

	/* Prologue: save callee-saved registers */
	pushq	%rbx
	pushq	%r13
	pushq	%r14
	pushq	%r15

	/* Keep alpha and beta in volatile xmm registers (no calls made) */
	vmovsd	%xmm0, %xmm0, %xmm5	/* xmm5 = alpha */
	vmovsd	%xmm1, %xmm1, %xmm6	/* xmm6 = beta  */

	/* r15 = row stride in bytes = 8*n */
	movq	%rdi, %r15
	shlq	$3, %r15

	/* r13 = tmp base (move before rcx is reused) */
	movq	%rcx, %r13

	/* rcx = vector loop element bound = n & ~3 */
	movq	%rdi, %rcx
	andq	$-4, %rcx

	/* r14 = y base, rbx = outer loop counter (rows remaining) */
	movq	%r9, %r14
	movq	%rdi, %rbx

	/* rsi = current A row pointer, rdx = current B row pointer,
	   r8  = x base (unchanged for the whole function).             */

.Louter:
	/* Zero per-row accumulators */
	vxorpd	%ymm0, %ymm0, %ymm0	/* accA (A row dot x) */
	vxorpd	%ymm1, %ymm1, %ymm1	/* accB (B row dot x) */

	xorq	%rax, %rax		/* j = 0 */

	/* -------- vector loop: full 4-element groups -------- */
.Lvloop:
	cmpq	%rcx, %rax
	jae	.Ltail

	vmovupd	(%r8,%rax,8), %ymm2	/* x[j..j+3] */
	vmovupd	(%rsi,%rax,8), %ymm3	/* A[i][j..j+3] */
	vmulpd	%ymm2, %ymm3, %ymm3
	vaddpd	%ymm3, %ymm0, %ymm0

	vmovupd	(%rdx,%rax,8), %ymm3	/* B[i][j..j+3] */
	vmulpd	%ymm2, %ymm3, %ymm3
	vaddpd	%ymm3, %ymm1, %ymm1

	addq	$4, %rax
	jmp	.Lvloop

	/* -------- scalar tail: 0..3 elements -------- */
.Ltail:
	cmpq	%rdi, %rax		/* while (j < n) */
	jae	.Lred

	vmovsd	(%r8,%rax,8), %xmm2	/* x[j] */
	vmovsd	(%rsi,%rax,8), %xmm3	/* A[i][j] */
	vmulsd	%xmm2, %xmm3, %xmm3
	vaddsd	%xmm3, %xmm0, %xmm0	/* adds into lane 0 of accA */

	vmovsd	(%rdx,%rax,8), %xmm3	/* B[i][j] */
	vmulsd	%xmm2, %xmm3, %xmm3
	vaddsd	%xmm3, %xmm1, %xmm1	/* adds into lane 0 of accB */

	incq	%rax
	jmp	.Ltail

	/* -------- per-row finish: reduce and combine -------- */
.Lred:
	/*
	 * accA = {d0,d1,d2,d3}.  After the in-lane vhaddpd:
	 *   ymm0 = {d0+d1, d0+d1, d2+d3, d2+d3}
	 * Cross the halves with an extract + scalar add.
	 */
	vhaddpd	%ymm0, %ymm0, %ymm0
	vextractf128 $1, %ymm0, %xmm2
	vaddsd	%xmm2, %xmm0, %xmm0	/* xmm0 = dot(A[i], x) */

	/* same for accB */
	vhaddpd	%ymm1, %ymm1, %ymm1
	vextractf128 $1, %ymm1, %xmm3
	vaddsd	%xmm3, %xmm1, %xmm1	/* xmm1 = dot(B[i], x) */

	/* tmp[i] = dot(A[i], x) */
	vmovsd	%xmm0, (%r13)

	/* y[i] = alpha * tmp[i] + beta * dot(B[i], x) */
	vmulsd	%xmm5, %xmm0, %xmm0
	vmulsd	%xmm6, %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	vmovsd	%xmm0, (%r14)

	/* Advance row pointers: A/B by one row, tmp/y by one element */
	addq	%r15, %rsi
	addq	%r15, %rdx
	addq	$8, %r13
	addq	$8, %r14

	decq	%rbx			/* n >= 1 guaranteed: do-while ok */
	jnz	.Louter

	/* Epilogue */
	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%rbx
	ret

	.size gesummv, .-gesummv
