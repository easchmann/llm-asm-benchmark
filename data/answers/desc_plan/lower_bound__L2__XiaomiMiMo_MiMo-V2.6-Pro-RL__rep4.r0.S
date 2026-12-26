/*
 * lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
 *
 * idx[t] = min { i in [0,n] : i == n or sorted[i] >= keys[t] }
 *
 * SysV gcc: rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
 * Uses only caller-saved GPRs (rax,rcx,rdx,rsi,rdi,r8-r11) and ymm0-ymm7:
 * nothing is pushed, no stack is touched, no function is called.
 *
 * Algorithm: binary search, 4 queries at a time inside one ymm register
 * (one 64-bit lane per query), with one AVX2 vpgatherqq per round.
 * Exact, data-independent round count R = bitlen(n), so lanes that converge
 * early are frozen with a per-lane "active" mask; the mask is also what keeps
 * the gather from ever reading sorted[n] for a lane whose answer is n.
 * The last q & 3 keys use a plain scalar binary search, because idx has
 * exactly q slots and a 32-byte store after the last full chunk would run
 * past the end of the array.
 */

	.text
	.globl	lower_bound
	.type	lower_bound, @function
lower_bound:
	movq	%rdx, %r11
	andq	$3, %r11			/* r11 = q & 3      (scalar tail) */
	andq	$-4, %rdx			/* rdx = q & ~3     (vector lanes) */

	bsrq	%rdi, %r9
	incq	%r9			/* r9 = R = bitlen(n) = number of rounds
					   (2^R > n, so the interval dies in R
					   rounds; n >= 1 => R >= 1) */

	/* ymm7 = {1,1,1,1} : used as "+1" for the lo = mid+1 update          */
	vpcmpeqd	%ymm7, %ymm7, %ymm7
	vpsrlq	$63, %ymm7, %ymm7

	testq	%rdx, %rdx
	jz	.L_tail			/* q < 4: everything is scalar        */

	.p2align 4
.L_vec_loop:					/* 4 keys per iteration            */
	vmovdqu	(%rcx), %ymm6		/* ymm6 = the 4 keys (fixed)      */
	vpxor	%ymm1, %ymm1, %ymm1	/* lo = 0                          */
	vpbroadcastq	%rdi, %ymm2	/* hi = n                          */
	movq	%r9, %rax		/* round counter                   */

	.p2align 4
.L_round:
	/* mid = lo + ((hi - lo) >> 1)  -- cannot overflow                     */
	vpsubq	%ymm1, %ymm2, %ymm3	/* ymm3 = hi - lo                  */
	vpsrlq	$1, %ymm3, %ymm3
	vpaddq	%ymm1, %ymm3, %ymm3	/* ymm3 = mid                      */

	/* active = (hi > lo) ? -1 : 0  (stops converged lanes)                */
	vpcmpgtq	%ymm1, %ymm2, %ymm5

	/* masked gather: lanes with active == 0 do no memory access at all,
	   so a lane that already returned n never reads sorted[n].           */
	vmovdqa	%ymm5, %ymm0		/* gather clobbers the mask        */
	vpgatherqq	%ymm0, (%rsi, %ymm3, 8), %ymm4	/* ymm4 = sorted[mid] */

	/* cmp = (key > sorted[mid]); move right iff sorted[mid] < key         */
	vpcmpgtq	%ymm4, %ymm6, %ymm0
	vpand	%ymm5, %ymm0, %ymm0	/* lmask = active & cmp            */
	vpandn	%ymm5, %ymm0, %ymm5	/* rmask = active & ~cmp           */

	/* lo += lmask ? (mid+1 - lo) : 0                                     */
	vpsubq	%ymm1, %ymm3, %ymm4	/* mid - lo                        */
	vpaddq	%ymm7, %ymm4, %ymm4	/*   + 1                           */
	vpand	%ymm0, %ymm4, %ymm4
	vpaddq	%ymm4, %ymm1, %ymm1

	/* hi -= rmask ? (hi - mid) : 0                                       */
	vpsubq	%ymm3, %ymm2, %ymm4	/* hi - mid                        */
	vpand	%ymm5, %ymm4, %ymm4
	vpsubq	%ymm4, %ymm2, %ymm2

	decq	%rax
	jnz	.L_round

	vmovdqu	%ymm1, (%r8)		/* lo == hi == answer               */
	addq	$32, %rcx		/* keys += 4                        */
	addq	$32, %r8		/* idx  += 4                        */
	subq	$4, %rdx
	jnz	.L_vec_loop

.L_tail:					/* q & 3 leftover keys            */
	testq	%r11, %r11
	jz	.L_done

.L_scalar_loop:
	movq	(%rcx), %rdx		/* key                              */
	xorl	%r10d, %r10d		/* lo = 0                           */
	movq	%rdi, %r9		/* hi = n                           */

	.p2align 4
.L_scalar_search:
	cmpq	%r9, %r10		/* lo >= hi ?                       */
	jae	.L_scalar_done
	movq	%r9, %rax
	subq	%r10, %rax
	shrq	$1, %rax
	addq	%r10, %rax		/* mid = lo + ((hi-lo) >> 1)        */
	cmpq	(%rsi, %rax, 8), %rdx	/* key - sorted[mid]  (signed)     */
	jle	.L_scalar_hi		/* key <= sorted[mid] -> hi = mid   */
	incq	%rax
	movq	%rax, %r10		/* lo = mid + 1                     */
	jmp	.L_scalar_search
.L_scalar_hi:
	movq	%rax, %r9		/* hi = mid                         */
	jmp	.L_scalar_search

.L_scalar_done:
	movq	%r10, (%r8)		/* answer                           */
	addq	$8, %rcx
	addq	$8, %r8
	decq	%r11
	jnz	.L_scalar_loop

.L_done:
	vzeroupper
	ret
	.size	lower_bound, . - lower_bound

	.section	.note.GNU-stack,"",@progbits
