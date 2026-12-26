/*
 * void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx);
 *
 *     idx[t] = min { i in [0,n] : i = n or sorted[i] >= keys[t] }   (0 <= t < q)
 *
 * x86-64 Linux, System V AMD64 ABI, GNU assembler, AT&T syntax.
 * AVX2 (4 lanes of 64-bit) + a small scalar tail.  No calls, no stack frame,
 * no callee-saved register is touched.  Every instruction is VEX encoded; no
 * EVEX / AVX-512 form is used anywhere (see the note at the broadcasts).
 *
 * Algorithm: binary search on sorted[] *inside*, SIMD across keys *outside*.
 * Four keys are searched concurrently in the 64-bit lanes of a ymm register;
 * the scattered lookups sorted[m] use AVX2 vpgatherqq.  Every search runs a
 * fixed number of iterations steps = floor(log2 n) + 1, which is enough to
 * shrink the interval to a single point; extra iterations are a fixed point
 * (see the comment at the update).  The q & 3 leftover keys use the identical
 * binary search in scalar form.
 *
 * Operand conventions (AT&T; sources reversed w.r.t. Intel syntax):
 *   vpsubq     %b, %a, %dst                   -> dst = a - b
 *   vpcmpgtq   %b, %a, %dst                   -> dst = (a > b)  [signed, 64-bit]
 *   vpgatherqq %mask, (%base,%idx,8), %dst
 * For a gather, dst / mask / index must be three distinct registers.
 */

	.text
	.globl	lower_bound
	.type	lower_bound, @function

lower_bound:
	/* ----------------- prologue: small constants ------------------ */

	bsrq	%rdi, %r9		/* r9 = floor(log2 n)        (n >= 1)   */
	incq	%r9			/* r9 = steps = floor(log2 n) + 1       */

	movq	%rdx, %r10
	andq	$3, %r10		/* r10 = q & 3 : scalar tail length     */
	andq	$-4, %rdx
	leaq	(%rcx,%rdx,8), %rdx	/* rdx = keys + 8*(q & ~3), end of the
					   vectorised section (32 B per iter)  */

	/*
	 * ymm8 = broadcast(n).
	 * Do NOT emit  vpbroadcastq %rdi, %ymm8 : the general-register
	 * source form of VPBROADCASTQ exists only with an EVEX (AVX-512VL)
	 * encoding and raises #UD on a plain AVX2 CPU.  Going through xmm
	 * keeps everything VEX encoded (AVX/AVX2 only).
	 */
	vmovq		%rdi, %xmm10
	vpbroadcastq	%xmm10, %ymm8
	vpcmpeqd	%ymm11, %ymm11, %ymm11	/* ymm11 = all ones = -1 per lane */

	/* ------------- vector loop: 4 keys per iteration --------------- */

.Lvec:
	cmpq	%rdx, %rcx
	jae	.Ltail
	vmovdqu	(%rcx), %ymm0		/* ymm0 = 4 keys                       */
	vpxor	%ymm1, %ymm1, %ymm1	/* lo = 0                              */
	vmovdqa	%ymm8, %ymm2		/* hi = n                              */
	movq	%r9, %rax		/* iteration counter                   */

.Lsearch:
	/* mid = lo + ((hi - lo) >> 1)  -- cannot overflow                  */
	vpsubq	%ymm1, %ymm2, %ymm3	/* ymm3 = hi - lo                      */
	vpsrlq	$1, %ymm3, %ymm3	/* ymm3 = (hi - lo) >> 1               */
	vpaddq	%ymm1, %ymm3, %ymm4	/* ymm4 = mid                          */

	/*
	 * m = min(mid, n-1), obtained from the mask of (mid == n).  mid == n
	 * can only occur in an already converged lane (lo == hi == n); the
	 * clamp keeps the gather from touching sorted[n].  In live lanes
	 * (lo < hi) we have mid <= n-1, so the clamp is a no-op there.
	 */
	vpcmpeqq	%ymm8, %ymm4, %ymm6	/* ymm6 = 0 or -1 : (mid == n)      */
	vpaddq	%ymm6, %ymm4, %ymm4	/* ymm4 = m = mid - (mid == n)         */

	/* ymm5 = sorted[m]   (dst, mask and index must differ)            */
	vmovdqa	%ymm11, %ymm7		/* gather mask: all lanes active        */
	vpgatherqq	%ymm7, (%rsi,%ymm4,8), %ymm5

	/* flag F = (sorted[m] < key)  ==  signed (key > sorted[m])        */
	vpcmpgtq	%ymm5, %ymm0, %ymm6

	/* t = m + 1 = m - (-1)                                            */
	vpsubq	%ymm11, %ymm4, %ymm10

	/*
	 * lo = F ? m+1 : lo
	 * hi = F ? hi  : m
	 * Selection x = (F & a) | (~F & b) using only commutative operands,
	 * so no operand-order polarity can be got wrong.
	 */
	vpxor	%ymm6, %ymm11, %ymm14		/* ~F                        */
	vpand	%ymm6, %ymm10, %ymm12		/* F  & (m+1)                */
	vpand	%ymm14, %ymm1, %ymm13		/* ~F &  lo                  */
	vpor	%ymm13, %ymm12, %ymm1		/* new lo                    */
	vpand	%ymm6, %ymm2, %ymm12		/* F  &  hi                  */
	vpand	%ymm14, %ymm4, %ymm13		/* ~F &  m                   */
	vpor	%ymm13, %ymm12, %ymm2		/* new hi                    */

	/*
	 * Fixed point, so overshooting iterations are harmless:
	 *   lo == hi == a < n  =>  sorted[a] >= key  =>  F == 0
	 *        => hi = m = a and lo unchanged.
	 *   lo == hi == n      =>  m = n-1 and sorted[n-1] < key (that is why
	 *        the answer is n)  =>  F == -1 => lo = (n-1)+1 = n, hi = n.
	 */
	decq	%rax
	jnz	.Lsearch

	vmovdqu	%ymm1, (%r8)		/* store 4 results                     */
	addq	$32, %rcx
	addq	$32, %r8
	jmp	.Lvec

	/* ------------- scalar tail: the remaining q & 3 keys ------------ */

.Ltail:
	testq	%r10, %r10
	jz	.Ldone

.Ltail_loop:
	movq	(%rcx), %rdx		/* key                                 */
	xorl	%eax, %eax		/* lo = 0                              */
	movq	%rdi, %r11		/* hi = n                              */

.Lscalar:
	cmpq	%r11, %rax
	jae	.Lstore			/* converged: lo == hi                 */
	movq	%r11, %r9
	subq	%rax, %r9
	shrq	$1, %r9
	addq	%rax, %r9		/* mid = lo + ((hi-lo)>>1) < hi <= n   */
	cmpq	(%rsi,%r9,8), %rdx	/* flags for key - sorted[mid]         */
	jg	.Lsetlo			/* key >  sorted[mid]: lo = mid + 1    */
	movq	%r9, %r11		/* key <= sorted[mid]: hi = mid        */
	jmp	.Lscalar

.Lsetlo:
	leaq	1(%r9), %rax
	jmp	.Lscalar

.Lstore:
	movq	%rax, (%r8)
	addq	$8, %rcx
	addq	$8, %r8
	decq	%r10
	jnz	.Ltail_loop

.Ldone:
	vzeroupper
	ret

	.size	lower_bound, .-lower_bound

	.section .note.GNU-stack,"",@progbits
