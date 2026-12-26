/* sort8.S -- void sort8(long n, long *a)
 *
 * Sorts, in place and in ascending order, each consecutive group of 8
 * signed 64-bit elements of a.  n is a positive multiple of 8.
 *
 * Method: per group, the 8 longs are loaded into 8 GPRs and ordered by
 * Batcher's odd-even mergesort network for 8 inputs (19 compare-exchanges,
 * depth 6).  Every compare-exchange is branchless: mov/cmp/cmovg/cmovg
 * (cmov does not clobber flags, so one cmp feeds both cmovs).
 *
 * System V ABI: rdi = n, rsi = a.  No calls, returns nothing.
 * Callee-saved registers used: rbx, rbp (saved/restored).
 */

	.text
	.globl	sort8
	.type	sort8, @function
	.p2align 4

/* CE p, q: signed compare-exchange, afterwards p = min(p,q), q = max(p,q).
 * Uses rbp as scratch. */
.macro CE p, q
	movq	\p, %rbp	/* t = p			*/
	cmpq	\q, \p		/* flags <- p - q (signed)	*/
	cmovgq	\q, \p		/* if p > q: p = q  -> p = min	*/
	cmovgq	%rbp, \q	/* if p > q: q = t  -> q = max	*/
.endm

sort8:
	pushq	%rbx
	pushq	%rbp
	leaq	(%rsi,%rdi,8), %rdi	/* rdi = end pointer = a + 8*n bytes */

	/* n >= 8 by contract, so the body always runs at least once and
	 * terminates exactly when rsi reaches the end pointer. */
.Lsort8_group:
	/* ---- load group: rax,rcx,rdx,r8,r9,r10,r11,rbx = e0..e7 ---- */
	movq	0(%rsi),  %rax		/* e0 */
	movq	8(%rsi),  %rcx		/* e1 */
	movq	16(%rsi), %rdx		/* e2 */
	movq	24(%rsi), %r8		/* e3 */
	movq	32(%rsi), %r9		/* e4 */
	movq	40(%rsi), %r10		/* e5 */
	movq	48(%rsi), %r11		/* e6 */
	movq	56(%rsi), %rbx		/* e7 */

	/* ---- Batcher odd-even mergesort network (19 CEs) ---- */
	/* stage 1: sort pairs */
	CE	%rax, %rcx		/* (0,1) */
	CE	%rdx, %r8		/* (2,3) */
	CE	%r9,  %r10		/* (4,5) */
	CE	%r11, %rbx		/* (6,7) */
	/* stage 2 */
	CE	%rax, %rdx		/* (0,2) */
	CE	%rcx, %r8		/* (1,3) */
	CE	%r9,  %r11		/* (4,6) */
	CE	%r10, %rbx		/* (5,7) */
	/* stage 3: halves 0..3 and 4..7 now sorted */
	CE	%rcx, %rdx		/* (1,2) */
	CE	%r10, %r11		/* (5,6) */
	/* stage 4: odd-even merge of the two sorted halves */
	CE	%rax, %r9		/* (0,4) */
	CE	%rcx, %r10		/* (1,5) */
	CE	%rdx, %r11		/* (2,6) */
	CE	%r8,  %rbx		/* (3,7) */
	/* stage 5 */
	CE	%rdx, %r9		/* (2,4) */
	CE	%r8,  %r10		/* (3,5) */
	/* stage 6 */
	CE	%rcx, %rdx		/* (1,2) */
	CE	%r8,  %r9		/* (3,4) */
	CE	%r10, %r11		/* (5,6) */

	/* ---- store sorted group back (all loads finished first) ---- */
	movq	%rax, 0(%rsi)
	movq	%rcx, 8(%rsi)
	movq	%rdx, 16(%rsi)
	movq	%r8,  24(%rsi)
	movq	%r9,  32(%rsi)
	movq	%r10, 40(%rsi)
	movq	%r11, 48(%rsi)
	movq	%rbx, 56(%rsi)

	addq	$64, %rsi		/* advance one group (8 * 8 bytes) */
	cmpq	%rdi, %rsi
	jb	.Lsort8_group

	popq	%rbp
	popq	%rbx
	ret

	.size	sort8, .-sort8
	.section .note.GNU-stack,"",@progbits
