/* void sort8(long n, long *a)
 *
 * Sorts each group of 8 consecutive longs with a fixed 19-comparator
 * sorting network, using branchless compare-exchange (cmp + two cmovg).
 *
 * System V: n in rdi, a in rsi.
 * rdi becomes the group count (n >> 3); rsi walks the array 64 bytes
 * per group.
 * Elements 0..7 live in rax, rcx, rdx, r8, r9, r10, r11, rbx.
 * rbp is the swap temporary.  rbx and rbp are callee-saved, so they
 * are pushed on entry and popped before return.
 */

	.text
	.globl	sort8
	.type	sort8, @function

/* Compare-exchange of registers pp and qq (signed):
 *   rbp = pp;  if (pp > qq) { pp = qq; qq = rbp; }
 * cmov does not touch the flags, so one cmp serves both moves. */
.macro CEX pp, qq
	mov	\pp, %rbp
	cmp	\qq, \pp		/* sets flags for pp - qq */
	cmovg	\qq, \pp		/* pp = min(pp, qq) */
	cmovg	%rbp, \qq		/* qq = max(pp, qq) */
.endm

sort8:
	push	%rbx
	push	%rbp
	shr	$3, %rdi		/* rdi = number of 8-element groups */

.Lgroup:
	/* load the 8 elements of the current group */
	mov	0(%rsi), %rax		/* v[0] */
	mov	8(%rsi), %rcx		/* v[1] */
	mov	16(%rsi), %rdx		/* v[2] */
	mov	24(%rsi), %r8		/* v[3] */
	mov	32(%rsi), %r9		/* v[4] */
	mov	40(%rsi), %r10		/* v[5] */
	mov	48(%rsi), %r11		/* v[6] */
	mov	56(%rsi), %rbx		/* v[7] */

	/* the 19 comparators of NET, in order */
	CEX %rax, %rcx			/* (0,1) */
	CEX %rdx, %r8			/* (2,3) */
	CEX %r9,  %r10			/* (4,5) */
	CEX %r11, %rbx			/* (6,7) */
	CEX %rax, %rdx			/* (0,2) */
	CEX %rcx, %r8			/* (1,3) */
	CEX %r9,  %r11			/* (4,6) */
	CEX %r10, %rbx			/* (5,7) */
	CEX %rcx, %rdx			/* (1,2) */
	CEX %r10, %r11			/* (5,6) */
	CEX %rax, %r9			/* (0,4) */
	CEX %r8,  %rbx			/* (3,7) */
	CEX %rcx, %r10			/* (1,5) */
	CEX %rdx, %r11			/* (2,6) */
	CEX %rcx, %r9			/* (1,4) */
	CEX %r8,  %r11			/* (3,6) */
	CEX %rdx, %r9			/* (2,4) */
	CEX %r8,  %r10			/* (3,5) */
	CEX %r8,  %r9			/* (3,4) */

	/* store the sorted group back */
	mov	%rax, 0(%rsi)
	mov	%rcx, 8(%rsi)
	mov	%rdx, 16(%rsi)
	mov	%r8,  24(%rsi)
	mov	%r9,  32(%rsi)
	mov	%r10, 40(%rsi)
	mov	%r11, 48(%rsi)
	mov	%rbx, 56(%rsi)

	add	$64, %rsi		/* next group */
	dec	%rdi
	jnz	.Lgroup

	pop	%rbp
	pop	%rbx
	ret
	.size	sort8, .-sort8

	.section	.note.GNU-stack,"",@progbits
