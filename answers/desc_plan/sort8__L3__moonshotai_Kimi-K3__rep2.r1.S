/* sort8.S
 *
 * void sort8(long n, long *a)
 *
 * Sorts each consecutive group of 8 signed 64-bit elements of a into
 * ascending order, in place.  n is a positive multiple of 8.
 *
 * System V AMD64 ABI:  rdi = n,  rsi = a.  No calls, no vector units.
 * Method: optimal 19-comparator sorting network (6 dependency layers),
 * executed branchlessly in GPRs with cmp/cmovg (signed 64-bit
 * compare-exchange).  One group per loop iteration.
 *
 * Register map while sorting one group:
 *   e0 = %rax   e1 = %rcx   e2 = %rdx   e3 = %r8
 *   e4 = %r9    e5 = %r10   e6 = %r11   e7 = %rbx
 *   %r12 = compare-exchange scratch
 *   %rdi = groups remaining (n >> 3), %rsi = current group pointer
 */
	.text
	.globl	sort8
	.type	sort8, @function
sort8:
	pushq	%rbx
	pushq	%r12
	shrq	$3, %rdi		/* rdi = number of groups (n / 8) */
	jz	.Ldone			/* defensive: n == 0 does nothing */

	.p2align 4
.Lgroup:
	/* ---- load the 8 elements of the current group ---- */
	movq	0(%rsi), %rax
	movq	8(%rsi), %rcx
	movq	16(%rsi), %rdx
	movq	24(%rsi), %r8
	movq	32(%rsi), %r9
	movq	40(%rsi), %r10
	movq	48(%rsi), %r11
	movq	56(%rsi), %rbx
	addq	$64, %rsi

	/* ---- Layer 1: (0,2) (1,3) (4,6) (5,7) ---- */
	movq	%rax, %r12
	cmpq	%rdx, %rax
	cmovg	%rdx, %rax
	cmovg	%r12, %rdx

	movq	%rcx, %r12
	cmpq	%r8, %rcx
	cmovg	%r8, %rcx
	cmovg	%r12, %r8

	movq	%r9, %r12
	cmpq	%r11, %r9
	cmovg	%r11, %r9
	cmovg	%r12, %r11

	movq	%r10, %r12
	cmpq	%rbx, %r10
	cmovg	%rbx, %r10
	cmovg	%r12, %rbx

	/* ---- Layer 2: (0,4) (1,5) (2,6) (3,7) ---- */
	movq	%rax, %r12
	cmpq	%r9, %rax
	cmovg	%r9, %rax
	cmovg	%r12, %r9

	movq	%rcx, %r12
	cmpq	%r10, %rcx
	cmovg	%r10, %rcx
	cmovg	%r12, %r10

	movq	%rdx, %r12
	cmpq	%r11, %rdx
	cmovg	%r11, %rdx
	cmovg	%r12, %r11

	movq	%r8, %r12
	cmpq	%rbx, %r8
	cmovg	%rbx, %r8
	cmovg	%r12, %rbx

	/* ---- Layer 3: (0,1) (2,3) (4,5) (6,7) ---- */
	movq	%rax, %r12
	cmpq	%rcx, %rax
	cmovg	%rcx, %rax
	cmovg	%r12, %rcx

	movq	%rdx, %r12
	cmpq	%r8, %rdx
	cmovg	%r8, %rdx
	cmovg	%r12, %r8

	movq	%r9, %r12
	cmpq	%r10, %r9
	cmovg	%r10, %r9
	cmovg	%r12, %r10

	movq	%r11, %r12
	cmpq	%rbx, %r11
	cmovg	%rbx, %r11
	cmovg	%r12, %rbx

	/* ---- Layer 4: (2,4) (3,5) ---- */
	movq	%rdx, %r12
	cmpq	%r9, %rdx
	cmovg	%r9, %rdx
	cmovg	%r12, %r9

	movq	%r8, %r12
	cmpq	%r10, %r8
	cmovg	%r10, %r8
	cmovg	%r12, %r10

	/* ---- Layer 5: (1,4) (3,6) ---- */
	movq	%rcx, %r12
	cmpq	%r9, %rcx
	cmovg	%r9, %rcx
	cmovg	%r12, %r9

	movq	%r8, %r12
	cmpq	%r11, %r8
	cmovg	%r11, %r8
	cmovg	%r12, %r11

	/* ---- Layer 6: (1,2) (3,4) (5,6) ---- */
	movq	%rcx, %r12
	cmpq	%rdx, %rcx
	cmovg	%rdx, %rcx
	cmovg	%r12, %rdx

	movq	%r8, %r12
	cmpq	%r9, %r8
	cmovg	%r9, %r8
	cmovg	%r12, %r9

	movq	%r10, %r12
	cmpq	%r11, %r10		/* fixed: compare e5 with e6 */
	cmovg	%r11, %r10
	cmovg	%r12, %r11

	/* ---- store the sorted group back ---- */
	movq	%rax, -64(%rsi)
	movq	%rcx, -56(%rsi)
	movq	%rdx, -48(%rsi)
	movq	%r8, -40(%rsi)
	movq	%r9, -32(%rsi)
	movq	%r10, -24(%rsi)
	movq	%r11, -16(%rsi)
	movq	%rbx, -8(%rsi)

	decq	%rdi
	jnz	.Lgroup

.Ldone:
	popq	%r12
	popq	%rbx
	ret
	.size	sort8, .-sort8
	.section	.note.GNU-stack,"",@progbits
