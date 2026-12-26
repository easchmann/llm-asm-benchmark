/*
 * lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
 *
 * For every key, idx[j] = first i with sorted[i] >= key, or n if none.
 *
 * Algorithm (identical to the obvious C reference):
 *
 *   for (j = 0; j < q; ++j) {
 *       long key = keys[j];
 *       long lo = 0, hi = n;
 *       while (lo < hi) {                 // loop body is branchless
 *           long mid = lo + ((hi - lo) >> 1);
 *           long v   = sorted[mid];
 *           if (v < key) lo = mid + 1; else hi = mid;
 *       }
 *       idx[j] = lo;
 *   }
 *
 * The reference is sped up by processing two independent keys interleaved in
 * one loop body: the two load chains are independent, so the OoO engine can
 * keep two memory accesses in flight per iteration and hide part of the L1
 * (or lower level) load latency.  Both searches must still be active for the
 * interleaved body to run (otherwise a completed lane could compute an index
 * of n and read past the end of `sorted`), so the loop stops as soon as
 * either lane has converged and the remaining lane is finished by a single
 * lane loop (which is also used for the odd key at the end).
 *
 * Everything is within bounds: with lo < hi one has mid < hi <= n, hence
 * mid <= n-1, so `sorted[mid]` is always a valid element.
 *
 * System V AMD64 Linux, GNU as, AT&T syntax.  No function is called.
 */

	.text
	.p2align 4
	.globl	lower_bound
	.type	lower_bound, @function
lower_bound:
	/* Arguments:
	 *   rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
	 * Callee saved state:
	 *   r12 = n       r13 = sorted   r14 = keys left
	 *   r15 = keys ptr              rbx = idx ptr
	 *   rbp = key #0 of a pair (key #1 lives in rdx)
	 */
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	%rdi, %r12			/* n        */
	movq	%rsi, %r13			/* sorted   */
	movq	%rdx, %r14			/* q        */
	movq	%rcx, %r15			/* keys     */
	movq	%r8,  %rbx			/* idx      */

	cmpq	$2, %r14
	jb	.Lsingle_outer			/* 0 or 1 key only */

	.p2align 4
.Ltwo_loop:
	movq	(%r15), %rbp			/* key #0   */
	movq	8(%r15), %rdx			/* key #1   */
	addq	$16, %r15

	xorl	%eax, %eax			/* lo0 = 0  */
	movq	%r12, %rcx			/* hi0 = n  */
	xorl	%esi, %esi			/* lo1 = 0  */
	movq	%r12, %rdi			/* hi1 = n  */

	.p2align 4
.Ltwo_body:
	/* mid0 = (lo0 + hi0) >> 1, mid1 = (lo1 + hi1) >> 1 */
	movq	%rax, %r8
	addq	%rcx, %r8
	shrq	%r8
	movq	%rsi, %r9
	addq	%rdi, %r9
	shrq	%r9

	/* issue both loads before touching either lane */
	movq	(%r13, %r8, 8), %r10		/* v0 = sorted[mid0] */
	movq	(%r13, %r9, 8), %r11		/* v1 = sorted[mid1] */

	/* key #0: if (v0 < key0) lo0 = mid0+1; else hi0 = mid0; */
	cmpq	%rbp, %r10			/* flags: v0 - key0  */
	leaq	1(%r8), %r10			/* mid0 + 1          */
	cmovl	%r10, %rax			/* lo0               */
	cmovge	%r8, %rcx			/* hi0               */

	/* key #1 */
	cmpq	%rdx, %r11			/* flags: v1 - key1  */
	leaq	1(%r9), %r11			/* mid1 + 1          */
	cmovl	%r11, %rsi			/* lo1               */
	cmovge	%r9, %rdi			/* hi1               */

	/* continue while lo0 < hi0 && lo1 < hi1 (unsigned: lo,hi in [0,n]) */
	cmpq	%rcx, %rax			/* lo0 ? hi0         */
	jae	.Ltwo_done
	cmpq	%rdi, %rsi			/* lo1 ? hi1         */
	jb	.Ltwo_body

.Ltwo_done:
	/* finish key #0 if it is still running */
	cmpq	%rcx, %rax
	jae	.Ltwo_store0
	.p2align 4
.Ltwo_tail0:
	movq	%rax, %r8
	addq	%rcx, %r8
	shrq	%r8
	movq	(%r13, %r8, 8), %r10
	cmpq	%rbp, %r10
	leaq	1(%r8), %r9
	cmovl	%r9, %rax
	cmovge	%r8, %rcx
	cmpq	%rcx, %rax
	jb	.Ltwo_tail0
.Ltwo_store0:
	movq	%rax, (%rbx)			/* idx[0] = lo0      */

	/* finish key #1 if it is still running */
	cmpq	%rdi, %rsi
	jae	.Ltwo_store1
	.p2align 4
.Ltwo_tail1:
	movq	%rsi, %r8
	addq	%rdi, %r8
	shrq	%r8
	movq	(%r13, %r8, 8), %r10
	cmpq	%rdx, %r10
	leaq	1(%r8), %r9
	cmovl	%r9, %rsi
	cmovge	%r8, %rdi
	cmpq	%rdi, %rsi
	jb	.Ltwo_tail1
.Ltwo_store1:
	movq	%rsi, 8(%rbx)			/* idx[1] = lo1      */

	addq	$16, %rbx
	subq	$2, %r14
	cmpq	$2, %r14
	jae	.Ltwo_loop

	.p2align 4
.Lsingle_outer:
	testq	%r14, %r14			/* at most one key left */
	jz	.Lfinish

	movq	(%r15), %rdx			/* key               */
	xorl	%eax, %eax			/* lo = 0            */
	movq	%r12, %r11			/* hi = n            */

	.p2align 4
.Lsingle:
	cmpq	%r11, %rax			/* lo ? hi           */
	jae	.Lsingle_store
	movq	%rax, %r8
	addq	%r11, %r8
	shrq	%r8				/* mid               */
	movq	(%r13, %r8, 8), %r10		/* v = sorted[mid]   */
	cmpq	%rdx, %r10			/* flags: v - key    */
	leaq	1(%r8), %r9			/* mid + 1           */
	cmovl	%r9, %rax			/* lo = mid+1 if v<key */
	cmovge	%r8, %r11			/* hi = mid   if v>=key */
	jmp	.Lsingle
.Lsingle_store:
	movq	%rax, (%rbx)			/* idx[odd] = lo     */

.Lfinish:
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret

	.size	lower_bound, .-lower_bound

	.section .note.GNU-stack,"",@progbits
