	.text
	.globl	lower_bound
	.type	lower_bound, @function

/*
 * void lower_bound(long n, const long *sorted, long q,
 *                  const long *keys, long *idx)
 *
 * rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
 *
 * For every key: position of the first element of sorted that is
 * not smaller than the key (== count of elements < key), or n.
 *
 * Main path: 4 keys at a time, each in its own AVX2 lane running a
 * simultaneous branchless binary search over the half-open interval
 * [lo, hi) = [0, n); sorted[mid] fetched per lane with vpgatherqq.
 * Leftover keys (q mod 4, and everything when q < 4) run a scalar
 * branchless cmov binary search.
 *
 * Invariants on every path: 0 <= lo <= hi <= n, so
 * 0 <= mid = lo + ((hi - lo) >> 1) <= n - 1 and every access to
 * sorted (scalar or gathered) is in bounds.  Each active lane
 * strictly shrinks hi - lo every iteration, so all loops terminate.
 *
 * Register assignment:
 *   rbx = sorted base, r12 = keys base, r13 = idx base
 *   r14 = n, r15 = q, r9 = j (keys processed so far)
 *   scalar: r10 = key, r11 = lo -> answer, rax = hi,
 *           rcx = mid, rdx = mid + 1
 *   vector: eax = lane activity mask
 *   ymm0 = 4 keys,  ymm1 = lo/answers, ymm2 = hi, ymm3 = mid,
 *   ymm4 = gathered sorted[mid],     ymm5 = active (hi > lo),
 *   ymm6 = take (sorted[mid] < key) & active,
 *   ymm7 = all ones (mid + 1 = mid - ymm7),
 *   ymm8 = gather mask copy, ymm9 = mid + 1
 */
lower_bound:
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	movq	%rdi, %r14			/* r14 = n */
	movq	%rsi, %rbx			/* rbx = sorted */
	movq	%rdx, %r15			/* r15 = q */
	movq	%rcx, %r12			/* r12 = keys */
	movq	%r8, %r13			/* r13 = idx */
	xorl	%r9d, %r9d			/* j = 0 */
	vpcmpeqd %ymm7, %ymm7, %ymm7		/* all ones */

	/* -------- vector groups: exactly floor(q/4) iterations -------- */
.Lvec_test:
	movq	%r15, %rax
	subq	%r9, %rax			/* remaining = q - j */
	cmpq	$4, %rax
	jl	.Ltail_test			/* fewer than 4 keys left */

	vmovdqu	(%r12,%r9,8), %ymm0		/* next 4 keys */
	vpxor	%ymm1, %ymm1, %ymm1		/* lo = 0 in all lanes */
	vmovq	%r14, %xmm2
	vpbroadcastq %xmm2, %ymm2		/* hi = n in all lanes */

.Lvloop:
	vpcmpgtq %ymm1, %ymm2, %ymm5		/* ymm5 = (hi > lo) */
	vmovmskpd %ymm5, %eax
	testl	%eax, %eax
	jz	.Lstore4			/* all lanes converged */
	vpsubq	%ymm1, %ymm2, %ymm3
	vpsrlq	$1, %ymm3, %ymm3
	vpaddq	%ymm1, %ymm3, %ymm3		/* mid = lo + ((hi-lo)>>1) */
	vmovdqa	%ymm5, %ymm8			/* gather mask */
	vpgatherqq %ymm8, (%rbx,%ymm3,8), %ymm4	/* sorted[mid] per lane */
	vpcmpgtq %ymm4, %ymm0, %ymm6		/* key > sorted[mid] */
	vpand	%ymm5, %ymm6, %ymm6		/* take &= active */
	vpsubq	%ymm7, %ymm3, %ymm9		/* mid + 1 */
	vpblendvb %ymm6, %ymm9, %ymm1, %ymm1	/* lo = take ? mid+1 : lo */
	vpblendvb %ymm6, %ymm2, %ymm3, %ymm2	/* hi = take ? hi : mid */
	jmp	.Lvloop

.Lstore4:
	vmovdqu	%ymm1, (%r13,%r9,8)		/* 4 answers */
	addq	$4, %r9
	jmp	.Lvec_test

	/* -------- scalar tail: q mod 4 keys (all of them if q < 4) -------- */
.Ltail_test:
	cmpq	%r9, %r15
	jle	.Ldone				/* j >= q : finished */

	movq	(%r12,%r9,8), %r10		/* r10 = key */
	xorl	%r11d, %r11d			/* lo = 0 */
	movq	%r14, %rax			/* hi = n (>= 1) */

.Lsloop:
	movq	%rax, %rcx
	subq	%r11, %rcx
	shrq	$1, %rcx
	addq	%r11, %rcx			/* mid = lo + ((hi-lo)>>1) */
	leaq	1(%rcx), %rdx			/* mid + 1 (flags intact) */
	cmpq	(%rbx,%rcx,8), %r10		/* flags: key - sorted[mid] */
	cmovg	%rdx, %r11			/* sorted[mid] < key: lo = mid+1 */
	cmovle	%rcx, %rax			/* else: hi = mid */
	cmpq	%r11, %rax
	ja	.Lsloop				/* while hi > lo */

	movq	%r11, (%r13,%r9,8)		/* one answer */
	incq	%r9
	jmp	.Ltail_test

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
