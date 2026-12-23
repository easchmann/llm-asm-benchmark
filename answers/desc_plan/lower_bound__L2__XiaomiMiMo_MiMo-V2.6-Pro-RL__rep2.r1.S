/*
 * lower_bound:
 *     For each t in [0, q):  idx[t] = min { i in [0,n] : i = n or sorted[i] >= keys[t] }
 *
 * x86-64, Linux, System V AMD64 ABI, GNU assembler, AT&T syntax.
 * Uses AVX2 (4 lanes of 64-bit), no calls, no stack frame, no callee-saved
 * register is modified.
 *
 * Arguments:  rdi = n,  rsi = sorted,  rdx = q,  rcx = keys,  r8 = idx
 *
 * Structure: binary search over sorted *inside*, SIMD over the keys *outside*.
 * The 64-bit lanes of a ymm register carry four independent searches; the
 * scattered reads of sorted[] are done with vpgatherqq.  Every search runs a
 * fixed number of iterations, steps = floor(log2 n) + 1, enough for the
 * interval to collapse to a point; further iterations are a fixed point (see
 * the comments at the update step).  The leftover q & 3 keys use the same
 * binary search written scalar.
 *
 * Operand conventions used below (AT&T order):
 *   vpsubq       %b, %a, %dst     ->  dst = a - b
 *   vpcmpgtq     %b, %a, %dst     ->  dst = (a > b)   (signed, 64-bit lanes)
 *   vpblendvb    %mask, %x, %y, %dst -> dst = mask ? x : y
 *   vpgatherqq   %mask, (%base,%idx,8), %dst
 * and alpha/beta, dst/mask/index of a gather must be three distinct registers.
 */

	.text
	.globl	lower_bound
	.type	lower_bound, @function

lower_bound:
	/* ------------- prologue: derive the small constants ------------- */

	bsrq	%rdi, %r9			/* r9 = floor(log2 n)  (n >= 1) */
	incq	%r9				/* r9 = steps = floor(log2 n) + 1 */
	leaq	-1(%rdi), %r11			/* r11 = n - 1 */

	movq	%rdx, %r10
	andq	$3, %r10			/* r10 = q & 3 : scalar tail length */
	andq	$-4, %rdx			/* rdx = q & ~3 */
	leaq	(%rcx,%rdx,8), %rdx		/* end of the vectorised key part */

	vpbroadcastq	%rdi, %ymm8		/* ymm8 = n */
	vpbroadcastq	%r11, %ymm9		/* ymm9 = n - 1 */
	vpcmpeqd	%ymm11, %ymm11, %ymm11	/* ymm11 = all ones = -1 per lane */

	/* ------------- vector loop: 4 keys per iteration ---------------- */

.Lvec:
	cmpq	%rdx, %rcx
	je	.Ltail
	vmovdqu	(%rcx), %ymm0			/* ymm0 = 4 keys */
	vpxor	%ymm1, %ymm1, %ymm1		/* lo = 0 */
	vmovdqa	%ymm8, %ymm2			/* hi = n */
	movq	%r9, %rax			/* iteration counter */

.Lsearch:
	/* mid = lo + ((hi - lo) >> 1)   -- no overflow */
	vpsubq	%ymm1, %ymm2, %ymm3		/* ymm3 = hi - lo */
	vpsrlq	$1, %ymm3, %ymm3		/* ymm3 = (hi - lo) >> 1 */
	vpaddq	%ymm1, %ymm3, %ymm4		/* ymm4 = mid */

	/*
	 * Clamp for the gather: m = (mid == n) ? n-1 : mid.
	 * mid == n happens only in an already converged lane (lo == hi == n),
	 * where the correct 0/-1 mask added to mid gives exactly n-1.
	 */
	vpcmpeqq %ymm8, %ymm4, %ymm6		/* 0 or -1 in each lane */
	vpaddq	%ymm6, %ymm4, %ymm4		/* ymm4 = m */

	/* ymm5 = sorted[m]  (dst, mask and index registers must differ) */
	vmovdqa	%ymm11, %ymm7			/* gather mask = all ones */
	vpgatherqq %ymm7, (%rsi,%ymm4,8), %ymm5

	/* flag = (sorted[m] < key)  i.e. signed  key > sorted[m] */
	vpcmpgtq %ymm5, %ymm0, %ymm6

	/*
	 * lo = flag ? m+1 : lo        m+1 = m - (-1)
	 * hi = flag ? hi  : m
	 *
	 * Fixed point:  lo == hi == a < n  =>  sorted[a] >= key  => flag false
	 *               => nothing changes.   lo == hi == n  =>  m = n-1 and
	 *               sorted[n-1] < key => flag true => lo = n, hi = n again.
	 */
	vpsubq	%ymm11, %ymm4, %ymm10		/* ymm10 = m + 1 */
	vpblendvb %ymm6, %ymm10, %ymm1, %ymm1	/* lo */
	vpblendvb %ymm6, %ymm2, %ymm4, %ymm2	/* hi */

	decq	%rax
	jnz	.Lsearch

	vmovdqu	%ymm1, (%r8)			/* store 4 results */
	addq	$32, %rcx
	addq	$32, %r8
	jmp	.Lvec

	/* ------------- scalar tail: the remaining q & 3 keys ------------ */

.Ltail:
	testq	%r10, %r10
	jz	.Ldone

.Ltail_loop:
	movq	(%rcx), %rdx			/* key = *keys */
	xorl	%eax, %eax			/* lo = 0 */
	movq	%rdi, %r11			/* hi = n */

.Lscalar:
	cmpq	%r11, %rax
	jae	.Lstore				/* lo == hi : converged */
	movq	%r11, %r9
	subq	%rax, %r9
	shrq	$1, %r9
	addq	%rax, %r9			/* mid = lo + ((hi-lo)>>1)  <  hi <= n */
	cmpq	(%rsi,%r9,8), %rdx		/* key - sorted[mid] */
	jg	.Lsetlo				/* key >  sorted[mid] -> lo = mid + 1 */
	movq	%r9, %r11			/* key <= sorted[mid] -> hi = mid */
	jmp	.Lscalar

.Lsetlo:
	leaq	1(%r9), %rax			/* lo = mid + 1 */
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
