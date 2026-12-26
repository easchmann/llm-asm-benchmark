/*
 *   void sort8(long n, long *a)
 *
 *   For each 0 <= g < n/8 the eight values a[8g] .. a[8g+7] are sorted
 *   ascending in place.
 *
 *   System V AMD64 ABI:  n = %rdi,  a = %rsi.
 *   No calls, no floating point/SIMD; %rbx and %r12 are saved/restored.
 *
 *   Method: the eight values live in general purpose registers and are
 *   sorted with Batcher's odd-even mergesort network for N = 8
 *   (19 compare-exchanges):
 *
 *     sort low  half (0..3): (0 1)(2 3)(0 2)(1 3)(1 2)
 *     sort high half (4..7): (4 5)(6 7)(4 6)(5 7)(5 6)
 *     merge              : (0 4)(1 5)(2 6)(3 7)
 *                          (2 4)(3 5)
 *                          (1 2)(3 4)(5 6)
 *
 *   Register map: 0=%rax 1=%rcx 2=%rdx 3=%r8 4=%r9 5=%r10 6=%r11 7=%rbx
 */

	.text
	.globl	sort8
	.type	sort8, @function

/*
 * CE x, y : signed compare-exchange; afterwards x <= y.
 *           Clobbers %r12.  Branch free: cmp + 2 cmov.
 *           cmp \x,\y sets flags = (\y - \x), so cmovl means (\y < \x).
 */
	.macro	CE  x, y
	cmpq	\x, \y			/* flags = y - x        */
	movq	\x, %r12		/* tmp  = x             */
	cmovl	\y, \x			/* x = min(x, y)        */
	cmovl	%r12, \y		/* y = max(x, y)        */
	.endm

sort8:
	pushq	%rbx
	pushq	%r12

	leaq	(%rsi,%rdi,8), %rdi	/* end = a + n  (bytes) */

	.p2align 4
.Lloop:
	cmpq	%rdi, %rsi
	jae	.Ldone

	/* ---- load one group of eight longs ---- */
	movq	 0(%rsi), %rax
	movq	 8(%rsi), %rcx
	movq	16(%rsi), %rdx
	movq	24(%rsi), %r8
	movq	32(%rsi), %r9
	movq	40(%rsi), %r10
	movq	48(%rsi), %r11
	movq	56(%rsi), %rbx

	/* ---- sort the low half:  (0 1)(2 3)(0 2)(1 3)(1 2) ---- */
	CE	%rax, %rcx
	CE	%rdx, %r8
	CE	%rax, %rdx
	CE	%rcx, %r8
	CE	%rcx, %rdx

	/* ---- sort the high half: (4 5)(6 7)(4 6)(5 7)(5 6) ---- */
	CE	%r9,  %r10
	CE	%r11, %rbx
	CE	%r9,  %r11
	CE	%r10, %rbx
	CE	%r10, %r11

	/* ---- merge the two sorted halves ---- */
	CE	%rax, %r9		/* (0 4) */
	CE	%rcx, %r10		/* (1 5) */
	CE	%rdx, %r11		/* (2 6) */
	CE	%r8,  %rbx		/* (3 7) */
	CE	%rdx, %r9		/* (2 4) */
	CE	%r8,  %r10		/* (3 5) */
	CE	%rcx, %rdx		/* (1 2) */
	CE	%r8,  %r9		/* (3 4) */
	CE	%r10, %r11		/* (5 6) */

	/* ---- store the sorted group back ---- */
	movq	%rax,  0(%rsi)
	movq	%rcx,  8(%rsi)
	movq	%rdx, 16(%rsi)
	movq	%r8,  24(%rsi)
	movq	%r9,  32(%rsi)
	movq	%r10, 40(%rsi)
	movq	%r11, 48(%rsi)
	movq	%rbx, 56(%rsi)

	addq	$64, %rsi		/* next group */
	jmp	.Lloop

.Ldone:
	popq	%r12
	popq	%rbx
	ret

	.size	sort8, .-sort8

	.section	.note.GNU-stack,"",@progbits
