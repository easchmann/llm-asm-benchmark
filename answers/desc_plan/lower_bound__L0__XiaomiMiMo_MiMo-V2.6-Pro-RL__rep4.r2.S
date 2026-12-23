/* ------------------------------------------------------------------
 * lower_bound.S
 *
 * void lower_bound(long n, const long *sorted, long q,
 *                  const long *keys, long *idx)
 *
 * System V AMD64: rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
 *
 * Reference semantics (lower bound):
 *     for (t = 0; t < q; t++) {
 *         long lo = 0, hi = n;
 *         while (lo < hi) {
 *             long mid = lo + (hi - lo) / 2;
 *             if (sorted[mid] < keys[t]) lo = mid + 1; else hi = mid;
 *         }
 *         idx[t] = lo;
 *     }
 *
 * Implementation notes:
 *   - The body of the search is branchless (cmp + cmov only); only the
 *     loop back edge branches.
 *   - Three queries are evaluated concurrently, so three independent
 *     chains of random accesses into `sorted` are in flight at a time.
 *   - The inner loop runs exactly k = bitlength(n) iterations:
 *     after k steps hi-lo <= floor(n / 2^k) = 0, so every lane converges.
 *   - A converged lane must stay frozen while the other lanes still
 *     iterate.  With answer a < n the lane keeps reading sorted[a] >= key
 *     and the update keeps lo = hi = a; with answer n the lane reads
 *     sorted[n-1] < key and the update keeps lo = hi = n.  The access
 *     index is therefore clamped to [0, n-1] before every load.
 *   - The remaining q % 3 queries use a plain scalar branchless search.
 *
 * Register map:
 *   %rbx = n - 1           (clamp constant)
 *   %rsi = sorted base
 *   %rcx = keys cursor     (+24 per group of 3, +8 per leftover query)
 *   %r8  = idx cursor      (same advance as %rcx)
 *   %rdx = queries still to process
 *   %rdi = inner loop countdown (k)
 *   %rax = mid, %r11 / %r10 = scratch
 *   lane 0: %r12 = lo, %r13 = hi
 *   lane 1: %r14 = lo, %r15 = hi
 *   lane 2: %r9  = lo, %r10 = hi
 *
 * Everything is done with plain x86-64 instructions; no callee saved
 * register other than the five pushed below is used, no frame is built.
 * ------------------------------------------------------------------ */

	.text
	.p2align 4
	.globl	lower_bound
	.type	lower_bound, @function

lower_bound:
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	leaq	-1(%rdi), %rbx		/* rbx = n - 1, n >= 1 */
	cmpq	$3, %rdx
	jb	.Ltail			/* fewer than 3 queries */

.Lbatch:
	leaq	1(%rbx), %rax		/* rax = n */
	bsrq	%rax, %rdi		/* floor(log2 n) */
	leal	1(%rdi), %edi		/* k = bitlength(n), 1 .. 64 */

	xorl	%r12d, %r12d
	movq	%rax, %r13		/* lane 0: lo = 0, hi = n */
	xorl	%r14d, %r14d
	movq	%rax, %r15		/* lane 1: lo = 0, hi = n */
	xorl	%r9d, %r9d
	movq	%rax, %r10		/* lane 2: lo = 0, hi = n */

	.p2align 4
.Linner:
	/* ---- lane 0, key = 0(%rcx) -------------------------------- */
	movq	%r13, %rax
	subq	%r12, %rax
	shrq	%rax
	addq	%r12, %rax		/* mid = lo + (hi-lo)/2 */
	cmpq	%rax, %rbx
	cmovl	%rbx, %rax		/* clamp mid to <= n-1 */
	movq	(%rsi,%rax,8), %r11	/* val = sorted[mid] */
	cmpq	%r11, 0(%rcx)		/* flags = key - val */
	leaq	1(%rax), %r11		/* mid+1, flags preserved */
	cmovg	%r11, %r12		/* val <  key -> lo = mid+1 */
	cmovle	%rax, %r13		/* val >= key -> hi = mid */

	/* ---- lane 1, key = 8(%rcx) ------------------------------- */
	movq	%r15, %rax
	subq	%r14, %rax
	shrq	%rax
	addq	%r14, %rax
	cmpq	%rax, %rbx
	cmovl	%rbx, %rax
	movq	(%rsi,%rax,8), %r11
	cmpq	%r11, 8(%rcx)
	leaq	1(%rax), %r11
	cmovg	%r11, %r14
	cmovle	%rax, %r15

	/* ---- lane 2, key = 16(%rcx) ------------------------------ */
	movq	%r10, %rax
	subq	%r9, %rax
	shrq	%rax
	addq	%r9, %rax
	cmpq	%rax, %rbx
	cmovl	%rbx, %rax
	movq	(%rsi,%rax,8), %r11
	cmpq	%r11, 16(%rcx)
	leaq	1(%rax), %r11
	cmovg	%r11, %r9
	cmovle	%rax, %r10

	decq	%rdi			/* exactly k iterations */
	jnz	.Linner

	movq	%r12, (%r8)		/* store the three answers */
	movq	%r14, 8(%r8)
	movq	%r9, 16(%r8)
	addq	$24, %rcx
	addq	$24, %r8
	subq	$3, %rdx
	cmpq	$3, %rdx
	jae	.Lbatch

.Ltail:
	testq	%rdx, %rdx
	jz	.Ldone

.Lquery:
	movq	(%rcx), %r11		/* key */
	xorl	%r12d, %r12d		/* lo = 0 */
	leaq	1(%rbx), %r13		/* hi = n */

	.p2align 4
.Lql:
	movq	%r13, %rax
	subq	%r12, %rax		/* gap = hi - lo */
	je	.Lqstore		/* converged */
	shrq	%rax
	addq	%r12, %rax		/* mid < hi <= n, always in range */
	cmpq	%r11, (%rsi,%rax,8)	/* flags = val - key */
	leaq	1(%rax), %r10		/* mid+1, flags preserved */
	cmovge	%rax, %r13		/* val >= key -> hi = mid */
	cmovl	%r10, %r12		/* val <  key -> lo = mid+1 */
	jmp	.Lql

.Lqstore:
	movq	%r12, (%r8)
	addq	$8, %rcx
	addq	$8, %r8
	decq	%rdx
	jnz	.Lquery

.Ldone:
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret

	.size	lower_bound, .-lower_bound

	.section	.note.GNU-stack,"",@progbits
