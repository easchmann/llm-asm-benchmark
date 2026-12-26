	.file	"lower_bound.S"

/*
 * void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx);
 *
 * System V AMD64 arguments:
 *      rdi = n       (always >= 1)
 *      rsi = sorted  (n longs, non-decreasing, may contain duplicates)
 *      rdx = q       (always >= 1)
 *      rcx = keys    (q longs)
 *      r8  = idx     (q longs, output only, undefined on entry)
 *
 * Result written for each t in [0,q):
 *      idx[t] = min { i : i == n || sorted[i] >= keys[t] }
 * i.e. the classic lower-bound binary search of keys[t] inside sorted[]:
 *
 *      lo = 0, hi = n
 *      while (lo < hi) {
 *          mid = lo + ((hi - lo) >> 1);       // lo <= mid < hi <= n
 *          if (sorted[mid] >= key) hi = mid;
 *          else                      lo = mid + 1;
 *      }
 *      idx[t] = lo;                            // lo == hi
 *
 * Each key is searched independently ("unrolled" only over the outer q
 * loop is not needed: the search body is the hot part, the outer loop is
 * a few instructions per key).  The mid point is always strictly below hi
 * (which is <= n) so the pivot fetch `[rsi + mid*8]` can never leave the
 * sorted array; no vector loads, no gather, no call, no stack frame
 * beyond four saved registers, no AVX-512.
 *
 * Register map (incoming registers are preserved where indicated):
 *      rdi = n             constant
 *      rsi = sorted        constant
 *      rdx = number of keys still to process (starts at q)
 *      rcx = next key      (advanced by 8)
 *      r8  = next result   (advanced by 8)
 *      rax = current key
 *      rbx = lo            (callee-saved, saved/restored)
 *      rbp = hi            (callee-saved, saved/restored)
 *      r13 = mid           (callee-saved, saved/restored)
 * Everything else is untouched, so no other callee-saved register is
 * used and `rsp` ends exactly where it started.
 *
 * Note: the AVX2 version of this search (four keys in the four 64-bit lanes,
 * pivots fetched with VPGATHERQQ) is deliberately not used here: the gather
 * syntax accepted by GNU as differs between binutils versions (and clang's
 * integrated assembler), while the plain scalar search below is guaranteed
 * to assemble everywhere and is branch-predictable and index-safe.
 */

	.text
	.globl	lower_bound
	.type	lower_bound, @function
lower_bound:
	pushq	%rbx				/* lo   */
	pushq	%rbp				/* hi   */
	pushq	%r13				/* mid  */

	testq	%rdx, %rdx			/* q >= 1 by contract, but be safe */
	jz	.Ldone

.Lkey:
	movq	(%rcx), %rax			/* key = *keys                       */
	xorl	%ebx, %ebx			/* lo  = 0                           */
	movq	%rdi, %rbp			/* hi  = n                           */

.Lbs:
	cmpq	%rbp, %rbx			/* lo >= hi  ->  search finished     */
	jae	.Lstore

	/* mid = lo + ((hi - lo) >> 1);   lo <= mid < hi <= n   */
	movq	%rbp, %r13
	subq	%rbx, %r13
	shrq	$1, %r13
	addq	%rbx, %r13

	cmpq	(%rsi, %r13, 8), %rax		/* flags = key - sorted[mid]         */
	jle	.Lhi				/* key <= sorted[mid]  ->  hi = mid  */
	leaq	1(%r13), %rbx			/* else lo = mid + 1                 */
	jmp	.Lbs
.Lhi:
	movq	%r13, %rbp			/* hi = mid                          */
	jmp	.Lbs

.Lstore:
	movq	%rbx, (%r8)			/* *idx = lo (= lower bound)         */
	addq	$8, %rcx			/* keys++                            */
	addq	$8, %r8				/* idx++                             */
	decq	%rdx
	jnz	.Lkey

.Ldone:
	popq	%r13
	popq	%rbp
	popq	%rbx
	ret

	.size	lower_bound, .-lower_bound
	.section	.note.GNU-stack,"",@progbits
