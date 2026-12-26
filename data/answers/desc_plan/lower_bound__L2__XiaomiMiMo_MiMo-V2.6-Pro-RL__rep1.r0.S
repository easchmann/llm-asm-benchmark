	.file	"lower_bound.S"
/*
 * void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
 *
 * System V AMD64:  rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
 *
 * For every key:  idx[t] = min { i : i = n or sorted[i] >= keys[t] }.
 *
 * Four keys are searched at once in the four 64-bit lanes of an AVX2
 * register (branch free binary search, pivots fetched one per lane with
 * VPGATHERQQ so `sorted' is never read out of bounds, no matter what n is).
 * The remaining 0..3 keys are solved by a plain scalar binary search.
 *
 * Note on GAS syntax: VPGATHERQQ is printed in AT&T as
 *     vpgatherqq (base, index, scale), %mask, %dest
 * i.e. the memory (index) operand first, then the mask, then the destination
 * (the mirror image of Intel's "dest, mask, mem").
 */

	.text
	.globl	lower_bound
	.type	lower_bound, @function
lower_bound:

	/* ---- prologue: derive K, the group count and the tail count ---- */

	bsrq	%rdi, %r9		/* floor(log2 n),  n >= 1 so the result is defined */
	leaq	1(%r9), %r9		/* K = floor(log2(n)) + 1 steps shrink [lo,hi) to nothing */
	movq	%rdx, %r11
	shrq	$2, %r11		/* full groups of 4 keys = q >> 2 */
	andl	$3, %edx		/* tail count R = q & 3 (rdx is dead afterwards) */

	/* constants (the legacy SSE move runs before any VEX instruction) */
	leaq	-1(%rdi), %rax
	movq	%rax, %xmm5
	vpcmpeqd %ymm6, %ymm6, %ymm6	/* all ones: gather mask source     */
	vpcmpeqd %ymm7, %ymm7, %ymm7
	vpsrlq	$63, %ymm7, %ymm7	/* {1,1,1,1}                        */
	vpbroadcastq %xmm5, %ymm5	/* {n-1, n-1, n-1, n-1}             */

	testq	%r11, %r11
	jz	.Ltail

	/* ---------------- loop over groups of 4 keys ---------------- */
.Lgroup:
	vmovdqu	(%rcx), %ymm4		/* 4 keys */
	vpxor	%ymm0, %ymm0, %ymm0	/* lo = 0 */
	vpaddq	%ymm5, %ymm7, %ymm1	/* hi = (n-1) + 1 = {n,n,n,n} */
	movq	%r9, %r10		/* inner counter = K */

.Lbs:
	/* mid = lo + ((hi - lo) >> 1) */
	vpsubq	%ymm0, %ymm1, %ymm2
	vpsrlq	$1, %ymm2, %ymm2
	vpaddq	%ymm0, %ymm2, %ymm2

	/* clamp mid to n-1: a lane already converged at lo == hi == n would
	   otherwise compute mid == n and read past the end of `sorted'. */
	vpcmpgtq %ymm5, %ymm2, %ymm8
	vpblendvb %ymm8, %ymm5, %ymm2, %ymm2	/* mid = (mid > n-1) ? n-1 : mid */

	/* pivot = sorted[mid] (per lane) */
	vmovdqa	%ymm6, %ymm3			/* gather mask (gather zeroes it) */
	vpgatherqq (%rsi, %ymm2, 8), %ymm3, %ymm9

	/* C = key > pivot  <=>  sorted[mid] < key */
	vpcmpgtq %ymm9, %ymm4, %ymm8

	vpblendvb %ymm8, %ymm1, %ymm2, %ymm1	/* hi = C ? hi    : mid   */
	vpaddq	%ymm7, %ymm2, %ymm2		/* mid + 1                */
	vpblendvb %ymm8, %ymm2, %ymm0, %ymm0	/* lo = C ? mid+1 : lo    */

	decq	%r10
	jnz	.Lbs

	vmovdqu	%ymm0, (%r8)			/* results  */
	addq	$32, %rcx			/* 4 keys   */
	addq	$32, %r8			/* 4 results */
	decq	%r11
	jnz	.Lgroup

	/* -------------- scalar tail: 0..3 remaining keys -------------- */
.Ltail:
	testq	%rdx, %rdx
	jz	.Ldone

.Ltloop:
	movq	(%rcx), %rax			/* key            */
	xorl	%r10d, %r10d			/* lo = 0         */
	movq	%rdi, %r11			/* hi = n         */
.Ltbs:
	cmpq	%r11, %r10
	jae	.Ltstore			/* lo >= hi: done */
	movq	%r11, %r9
	subq	%r10, %r9
	shrq	$1, %r9
	addq	%r10, %r9			/* mid = lo + ((hi-lo)>>1) */
	cmpq	(%rsi, %r9, 8), %rax		/* key - sorted[mid] */
	jle	.Lthi				/* key <= sorted[mid]  ->  hi = mid */
	leaq	1(%r9), %r10			/* else  lo = mid + 1            */
	jmp	.Ltbs
.Lthi:
	movq	%r9, %r11
	jmp	.Ltbs

.Ltstore:
	movq	%r10, (%r8)			/* *idx++ = lo    */
	addq	$8, %rcx
	addq	$8, %r8
	decq	%rdx
	jnz	.Ltloop

.Ldone:
	vzeroupper
	ret

	.size	lower_bound, .-lower_bound
	.section	.note.GNU-stack,"",@progbits
