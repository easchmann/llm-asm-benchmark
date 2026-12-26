/*
 * void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx);
 *
 * x86-64 (System V ABI), GNU assembler, AT&T syntax.
 *
 *   %rdi = n        %rsi = sorted   %rdx = q
 *   %rcx = keys     %r8  = idx
 *
 * Computes, for every t in [0, q):
 *     long lo = 0, hi = n;
 *     while (lo < hi) {
 *         long mid = lo + (hi - lo) / 2;
 *         if (sorted[mid] < keys[t]) lo = mid + 1; else hi = mid;
 *     }
 *     idx[t] = lo;
 *
 * The comparison is predicate (cmov) based: only the loop-branch itself is
 * conditional per iteration, so unpredictable key values do not produce
 * branch mispredictions inside the search.
 *
 * Register allocation:
 *   %rsi = sorted base (fixed)          %r12 = n (callee saved, spilled once)
 *   %r9  = keys walking pointer         %rax = current key
 *   %r8  = idx walking pointer          %rdi = lo
 *   %rdx = remaining queries            %rcx = hi
 *                                       %r10 = mid
 *                                       %r11 = mid + 1 / sorted[mid]
 */

	.file	"lower_bound.S"

	.text
	.globl	lower_bound
	.type	lower_bound, @function

lower_bound:
	pushq	%r12
	movq	%rdi, %r12		/* r12 = n                      */
	movq	%rcx, %r9		/* r9  = keys (reading cursor)  */

	testq	%rdx, %rdx
	jz	.Ldone			/* q == 0: nothing to do        */
	testq	%r12, %r12
	jz	.Ln_zero		/* n == 0: every answer is 0    */

	.p2align 4
.Lquery:
	movq	(%r9), %rax		/* rax = keys[t]                */
	xorq	%rdi, %rdi		/* lo = 0                       */
	movq	%r12, %rcx		/* hi = n                       */

	.p2align 4
.Lsearch:
	movq	%rcx, %r10		/* r10 = hi - lo                */
	subq	%rdi, %r10
	shrq	%r10			/* r10 = (hi - lo) / 2          */
	addq	%rdi, %r10		/* r10 = mid = lo + (hi-lo)/2   */
	movq	(%rsi,%r10,8), %r11	/* r11 = sorted[mid]            */
	cmpq	%rax, %r11		/* flags = sorted[mid] - key    */
	leaq	1(%r10), %r11		/* r11 = mid + 1 (keeps flags)  */
	cmovl	%r11, %rdi		/* sorted[mid] <  key -> lo = mid+1 */
	cmovge	%r10, %rcx		/* sorted[mid] >= key -> hi = mid   */
	cmpq	%rcx, %rdi		/* while (lo < hi)              */
	jl	.Lsearch

	movq	%rdi, (%r8)		/* idx[t] = lo                  */
	addq	$8, %r9			/* ++keys                       */
	addq	$8, %r8			/* ++idx                        */
	subq	$1, %rdx		/* --q  (fuses with jnz)        */
	jnz	.Lquery

.Ldone:
	popq	%r12
	ret

	.p2align 4
.Ln_zero:				/* defensive: n == 0 -> idx[t] = 0 */
	xorl	%eax, %eax
.Ln_zero_loop:
	movq	%rax, (%r8)
	addq	$8, %r8
	subq	$1, %rdx
	jnz	.Ln_zero_loop
	popq	%r12
	ret

	.size	lower_bound, .-lower_bound

	.section	.note.GNU-stack,"",@progbits
