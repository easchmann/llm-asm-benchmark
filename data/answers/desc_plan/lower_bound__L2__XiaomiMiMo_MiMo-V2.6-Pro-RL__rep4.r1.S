/*
 * void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
 *
 * idx[t] = min { i in [0,n] : i == n or sorted[i] >= keys[t] }   for 0 <= t < q
 *
 * SysV ABI arguments: rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
 * Only caller-saved GPRs (rax,rcx,rdx,rsi,rdi,r8-r11) and ymm0-ymm8 are used:
 * nothing is pushed, the stack is untouched, no function is called.
 *
 * Algorithm: binary search.  Four queries run in parallel inside one ymm
 * register (one 64-bit lane per query) with one AVX2 vpgatherqq per round.
 * The number of rounds is the fixed, data-independent value R = bitlen(n)
 * (2^R > n, so every lane has converged after R rounds), while lanes that
 * converge early are frozen with a per-lane "active" mask.  The same mask is
 * what keeps the gather from ever reading sorted[n] for a lane whose answer
 * is n (such a lane is masked off and performs no memory access at all).
 *
 * The remaining q & 3 keys are handled by a scalar binary search, because
 * idx has exactly q elements and a 32-byte store after the last full chunk
 * would run past the end of the array.
 *
 * NOTE: only AVX2/AVX instructions are used; in particular there is no
 * "vpbroadcastq reg64, ymm" (that variety is EVEX/AVX-512 only and would
 * raise #UD on a non-AVX-512 CPU).  n is moved to an xmm register first and
 * then broadcast with the AVX2 "vpbroadcastq xmm -> ymm" form.
 */

	.text
	.globl	lower_bound
	.type	lower_bound, @function
lower_bound:
	movq	%rdx, %r11
	andq	$3, %r11			/* r11 = q & 3  (scalar tail)  */
	andq	$-4, %rdx			/* rdx = q & ~3 (vector work)  */

	bsrq	%rdi, %r9			/* n >= 1, so this is defined  */
	incq	%r9			/* r9 = R = bitlen(n) rounds */

	/* ymm7 = {1,1,1,1} : "+1" constant for the lo = mid+1 update       */
	vpcmpeqd	%ymm7, %ymm7, %ymm7
	vpsrlq	$63, %ymm7, %ymm7

	/* ymm8 = {n,n,n,n} : initial value of hi.         */
	/* (vpbroadcastq from a GPR does not exist in AVX2;   */
	/*  the xmm-source form is the AVX2 one.)             */
	vmovq	%rdi, %xmm8			/* xmm8 low 64 bits = n  */
	vpbroadcastq	%xmm8, %ymm8		/* AVX2: xmm -> ymm broadcast */

	testq	%rdx, %rdx
	jz	.L_tail			/* q < 4: all keys go to the tail */

	.p2align 4
.L_vec_loop:					/* 4 keys per iteration        */
	vmovdqu	(%rcx), %ymm6		/* ymm6 = 4 keys (constant)  */
	vpxor	%ymm1, %ymm1, %ymm1	/* lo = 0                      */
	vmovdqa	%ymm8, %ymm2		/* hi = n                      */
	movq	%r9, %rax			/* round counter = R           */

	.p2align 4
.L_round:
	/* mid = lo + ((hi - lo) >> 1)  -- cannot overflow                 */
	vpsubq	%ymm1, %ymm2, %ymm3		/* hi - lo                 */
	vpsrlq	$1, %ymm3, %ymm3
	vpaddq	%ymm1, %ymm3, %ymm3		/* mid                     */

	/* active = (hi > lo) ? -1 : 0  -- freezes converged lanes        */
	vpcmpgtq	%ymm1, %ymm2, %ymm5

	/* masked gather: inactive lanes perform no memory access at all  */
	/* (the mask register is clobbered by the gather, so copy it).    */
	vmovdqa	%ymm5, %ymm0
	vpgatherqq	%ymm0, (%rsi, %ymm3, 8), %ymm4	/* ymm4 = sorted[mid] */

	/* move right iff sorted[mid] < key, i.e. iff key > sorted[mid]   */
	vpcmpgtq	%ymm4, %ymm6, %ymm0		/* cp = key > v          */
	vpand	%ymm5, %ymm0, %ymm0		/* lmask = active & cp   */
	vpandn	%ymm5, %ymm0, %ymm5		/* rmask = active & !cp  */

	/* lo = lmask ? mid+1 : lo                                         */
	vpsubq	%ymm1, %ymm3, %ymm4		/* mid - lo              */
	vpaddq	%ymm7, %ymm4, %ymm4		/*        + 1            */
	vpand	%ymm0, %ymm4, %ymm4
	vpaddq	%ymm4, %ymm1, %ymm1

	/* hi = rmask ? mid : hi                                            */
	vpsubq	%ymm3, %ymm2, %ymm4		/* hi - mid              */
	vpand	%ymm5, %ymm4, %ymm4
	vpsubq	%ymm4, %ymm2, %ymm2

	decq	%rax
	jnz	.L_round

	vmovdqu	%ymm1, (%r8)			/* lo == hi == answer    */
	addq	$32, %rcx			/* keys += 4             */
	addq	$32, %r8			/* idx  += 4             */
	subq	$4, %rdx
	jnz	.L_vec_loop

.L_tail:					/* the q & 3 leftover keys  */
	testq	%r11, %r11
	jz	.L_done

.L_scalar_loop:
	movq	(%rcx), %rdx			/* key                    */
	xorl	%r10d, %r10d			/* lo = 0                 */
	movq	%rdi, %r9			/* hi = n                 */

	.p2align 4
.L_scalar_search:
	cmpq	%r9, %r10			/* lo < hi ?              */
	jae	.L_scalar_done
	movq	%r9, %rax
	subq	%r10, %rax
	shrq	$1, %rax
	addq	%r10, %rax			/* mid = lo + ((hi-lo)>>1) */
	cmpq	(%rsi, %rax, 8), %rdx		/* key - sorted[mid]      */
	jle	.L_scalar_hi			/* key <= v  -> hi = mid   */
	incq	%rax
	movq	%rax, %r10			/* lo = mid + 1            */
	jmp	.L_scalar_search
.L_scalar_hi:
	movq	%rax, %r9			/* hi = mid                */
	jmp	.L_scalar_search

.L_scalar_done:
	movq	%r10, (%r8)			/* answer                  */
	addq	$8, %rcx
	addq	$8, %r8
	decq	%r11
	jnz	.L_scalar_loop

.L_done:
	vzeroupper
	ret
	.size	lower_bound, . - lower_bound

	.section	.note.GNU-stack,"",@progbits
