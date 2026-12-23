/*
 * void lower_bound(long n, const long *sorted, long q,
 *                  const long *keys, long *idx);
 *
 * x86-64 Linux, System V AMD64 ABI, AT&T syntax, AVX2 (no AVX-512).
 *
 *   Phase A: queries come in blocks of 4 (one ymm = 4 x 64-bit lanes); each
 *            block runs 4 independent binary searches with a vectorized
 *            bisection whose element fetch is one masked vpgatherqq.
 *   Phase B: the remaining q & 3 queries are done with a scalar search.
 *
 * Two implementation notes vs. the plan of record (both semantics-preserving):
 *   - vpgatherqq clears its mask register, so the "active" mask is copied to a
 *     scratch register before the gather; the original is needed afterwards
 *     to mask the comparison result.
 *   - the per-lane "lo"/"hi" selects use vpand / vpandn / vpor instead of
 *     vpblendvb.  The result is identical and the operand roles are trivially
 *     unambiguous here ("pandn" style: dst = printed-2nd AND NOT printed-1st).
 *
 * Register map (after the prologue):
 *   r15 = n, r12 = sorted, r13 = keys cursor, r14 = idx cursor,
 *   ebx = q & 3 (tail count), rdx = q / 4 (block count), r10d = k = bsrl(n)+1
 *   ymm0 = 4 keys, ymm1 = lo, ymm2 = hi, ymm5 = active, ymm6 = advance,
 *   ymm7 = retreat, ymm4 = gathered data, ymm10 = {1,1,1,1}, ymm12 = {n,n,n,n}
 */

	.text
	.globl	lower_bound
	.type	lower_bound, @function
	.p2align 4
lower_bound:
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	%rdi, %r15		/* r15 = n                  */
	movq	%rsi, %r12		/* r12 = sorted             */
	movq	%rcx, %r13		/* r13 = keys   (cursor)    */
	movq	%r8,  %r14		/* r14 = idx    (cursor)    */

	movl	%edx, %ebx
	andl	$3, %ebx		/* ebx = r = q & 3          */
	shrq	$2, %rdx		/* rdx = B = q >> 2         */

	bsrq	%r15, %rax
	leal	1(%rax), %r10d		/* k = floor(log2 n) + 1    */

	/* vector constants */
	vpcmpeqd	%ymm9, %ymm9, %ymm9	/* ymm9  = all ones        */
	vpsrlq	$63, %ymm9, %ymm10	/* ymm10 = {1,1,1,1}       */
	vpbroadcastq	%r15, %ymm12	/* ymm12 = {n,n,n,n}       */

	testq	%rdx, %rdx
	jz	.Ltail

	.p2align 4,,15
.Lblock:
	/* ---------- one block of 4 queries ---------- */
	vmovdqu	(%r13), %ymm0		/* ymm0 = keys[t .. t+3]    */
	vpxor	%ymm1, %ymm1, %ymm1	/* ymm1 = lo = 0            */
	vmovdqa	%ymm12, %ymm2		/* ymm2 = hi = n            */
	movl	%r10d, %ecx		/* k bisection steps        */

	.p2align 4,,15
.Lbisect:
	vpcmpgtq	%ymm1, %ymm2, %ymm5	/* ymm5 = active = (hi > lo)     */
	vpsubq	%ymm1, %ymm2, %ymm3	/* ymm3 = hi - lo                */
	vpsrlq	$1, %ymm3, %ymm8	/* ymm8 = (hi - lo) >> 1         */
	vpaddq	%ymm1, %ymm8, %ymm8	/* ymm8 = mid = lo + (hi-lo)/2   */

	vmovdqa	%ymm5, %ymm13		/* gather zeroes its mask reg    */
	vpgatherqq	%ymm13, (%r12,%ymm8,8), %ymm4	/* ymm4 = sorted[mid] */

	vpcmpgtq	%ymm4, %ymm0, %ymm6	/* ymm6 = (sorted[mid] < key)    */
	vpandn	%ymm6, %ymm5, %ymm7	/* ymm7 = active & ~lt  => hi:=mid */
	vpand	%ymm6, %ymm5, %ymm6	/* ymm6 = active &  lt  => lo:=mid+1 */

	/* lo = active&lt ? mid + 1 : lo  (converged lanes: frozen) */
	vpaddq	%ymm10, %ymm8, %ymm3	/* ymm3 = mid + 1                */
	vpand	%ymm3, %ymm6, %ymm11
	vpandn	%ymm6, %ymm1, %ymm1
	vpor	%ymm11, %ymm1, %ymm1

	/* hi = active&~lt ? mid : hi                                   */
	vpand	%ymm8, %ymm7, %ymm11
	vpandn	%ymm7, %ymm2, %ymm2
	vpor	%ymm11, %ymm2, %ymm2

	subl	$1, %ecx
	jnz	.Lbisect

	vmovdqu	%ymm1, (%r14)		/* idx[t .. t+3] = lo            */
	addq	$32, %r13
	addq	$32, %r14
	subq	$1, %rdx
	jnz	.Lblock

.Ltail:
	/* ---------- scalar tail: q & 3 remaining queries ---------- */
	testl	%ebx, %ebx
	jz	.Ldone

	.p2align 4,,15
.Ltail_loop:
	movq	(%r13), %rax		/* key                          */
	xorl	%ecx, %ecx		/* lo = 0                       */
	movq	%r15, %rdx		/* hi = n                       */

	.p2align 4,,15
.Ltail_search:
	movq	%rdx, %rsi
	subq	%rcx, %rsi		/* hi - lo                      */
	shrq	$1, %rsi
	addq	%rcx, %rsi		/* mid = lo + (hi - lo) / 2     */
	movq	(%r12,%rsi,8), %r11	/* v = sorted[mid]              */
	movq	%rcx, %r9		/* lo (default)                 */
	leaq	1(%rsi), %r8		/* mid + 1                      */
	cmpq	%rax, %r11		/* v - key                      */
	cmovl	%r8, %r9		/* v <  key : lo = mid + 1      */
	cmovge	%rsi, %rdx		/* v >= key : hi = mid          */
	movq	%r9, %rcx
	cmpq	%rcx, %rdx
	ja	.Ltail_search		/* while (lo < hi)              */

	movq	%rcx, (%r14)		/* idx[t] = lo                  */
	addq	$8, %r13
	addq	$8, %r14
	subl	$1, %ebx
	jnz	.Ltail_loop

.Ldone:
	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret

	.size	lower_bound, .-lower_bound
	.section	.note.GNU-stack,"",@progbits
