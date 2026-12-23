/* double nrm2(long n, const double *x)                                  */
/* System V AMD64: n -> RDI, x -> RSI, double result returned in XMM0    */
/* AVX for the main loop, SSE2 for tail and reduction. No AVX-512.      */

	.text
	.globl nrm2
nrm2:
	/* YMM1 = vector accumulator, start at zero */
	vpxor	%ymm1, %ymm1, %ymm1

	/* trip count for the 4-double vector loop: rax = n >> 2 */
	movq	%rdi, %rax
	shrq	$2, %rax
	testq	%rax, %rax
	jz	.Ltail

.Lvec_loop:
	vmovupd	(%rsi), %ymm2
	vmulpd	%ymm2, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm1, %ymm1
	addq	$32, %rsi
	decq	%rax
	jnz	.Lvec_loop

.Ltail:
	/* rcx = rem = n & 3 */
	movq	%rdi, %rcx
	andq	$3, %rcx

	/* xmm3 = tail accumulator, zeroed */
	pxor	%xmm3, %xmm3

	/* when rem >= 2: process two doubles with one 128-bit load */
	testq	$2, %rcx
	jz	.Lrem1
	movupd	(%rsi), %xmm2
	mulpd	%xmm2, %xmm2
	addpd	%xmm2, %xmm3
	addq	$16, %rsi

.Lrem1:
	/* when rem is odd: process one double scalar */
	testq	$1, %rcx
	jz	.Lreduce
	movsd	(%rsi), %xmm2
	mulsd	%xmm2, %xmm2
	addsd	%xmm2, %xmm3

.Lreduce:
	/* horizontal reduction of YMM1 down to a scalar in XMM1 */
	vextractf128	$1, %ymm1, %xmm2
	addpd	%xmm2, %xmm1
	/* XMM1 = [x0^2+x2^2, x1^2+x3^2]; now add high lane into low lane.
	   NOTE: shufpd with src == dst cannot swap lanes, so use movhlps
	   with a scratch register to bring the high lane down. */
	movhlps	%xmm1, %xmm2	/* xmm2 low lane = xmm1 high lane */
	addsd	%xmm2, %xmm1
	/* XMM1 low lane: total sum of squares of the vector body */

	/* add the tail accumulator */
	addsd	%xmm3, %xmm1

	/* final square root, result in XMM0 */
	sqrtsd	%xmm1, %xmm0
	vzeroupper
	ret
