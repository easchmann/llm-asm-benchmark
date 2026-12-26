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
	jz	.Lhreduc
	movsd	(%rsi), %xmm2
	mulsd	%xmm2, %xmm2
	addsd	%xmm2, %xmm3

.Lhreduc:
	/* Horizontal-reduce the tail accumulator XMM3 so that the total
	   tail sum of squares is a single scalar in its low lane.
	   (Bug fix: after the 2-element pair + 1 scalar, the sum is split
	   across both lanes of XMM3 — e.g. {x4^2+x6^2, x5^2} — so a plain
	   addsd only picked up the low lane and dropped the high-lane
	   element. Combine the lanes here.) */
	movhlps	%xmm3, %xmm2		/* xmm2 low lane = xmm3 high lane */
	addsd	%xmm2, %xmm3		/* xmm3 low lane = full tail sum  */

	/* horizontal reduction of YMM1 down to a scalar in XMM1 */
	vextractf128	$1, %ymm1, %xmm2	/* xmm2 = {s2, s3} */
	addpd	%xmm2, %xmm1		/* xmm1 = {s0+s2, s1+s3} */
	movhlps	%xmm1, %xmm2		/* xmm2 low lane = xmm1 high lane */
	addsd	%xmm2, %xmm1		/* xmm1 low lane = s0+s1+s2+s3 */

	/* add the (now scalar) tail accumulator */
	addsd	%xmm3, %xmm1

	/* final square root, result in XMM0 */
	sqrtsd	%xmm1, %xmm0
	vzeroupper
	ret
