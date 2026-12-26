/* sort8(long n, long *a) — System V AMD64 ABI
 *   rdi = n  (positive multiple of 8)
 *   rsi = a
 *
 * Sorts each block of 8 elements in place using the 19-comparator
 * sorting network given in the problem statement.
 *
 * Element-to-register mapping inside a block:
 *   v[0]=%rax  v[1]=%rcx  v[2]=%rdx  v[3]=%r8
 *   v[4]=%r9   v[5]=%r10  v[6]=%r11  v[7]=%rbx
 *   %rbp = temporary (old v[p])
 */

	.text
	.globl	sort8
	.type	sort8, @function

/* compare-exchange:
 *   lo = v[p], hi = v[q];  if (lo > hi) { v[p] = hi; v[q] = lo; }
 *   branches-free: one signed compare, two conditional moves
 *   (cmov does not affect the flags).
 */
.macro	cmpx	p, q
	movq	\p, %rbp
	cmpq	\q, \p
	cmovgq	\q, \p
	cmovgq	%rbp, \q
.endm

sort8:
	pushq	%rbx
	pushq	%rbp

	shrq	$3, %rdi		/* number of 8-element groups */
	testq	%rdi, %rdi
	je	.Ldone

	.p2align 4
.Lgroup:
	movq	 0(%rsi), %rax		/* v[0] */
	movq	 8(%rsi), %rcx		/* v[1] */
	movq	16(%rsi), %rdx		/* v[2] */
	movq	24(%rsi), %r8		/* v[3] */
	movq	32(%rsi), %r9		/* v[4] */
	movq	40(%rsi), %r10		/* v[5] */
	movq	48(%rsi), %r11		/* v[6] */
	movq	56(%rsi), %rbx		/* v[7] */

	cmpx	%rax , %rcx		/* {0,1} */
	cmpx	%rdx , %r8		/* {2,3} */
	cmpx	%r9  , %r10		/* {4,5} */
	cmpx	%r11 , %rbx		/* {6,7} */
	cmpx	%rax , %rdx		/* {0,2} */
	cmpx	%rcx , %r8		/* {1,3} */
	cmpx	%r9  , %r11		/* {4,6} */
	cmpx	%r10 , %rbx		/* {5,7} */
	cmpx	%rcx , %rdx		/* {1,2} */
	cmpx	%r10 , %r11		/* {5,6} */
	cmpx	%rax , %r9		/* {0,4} */
	cmpx	%r8  , %rbx		/* {3,7} */
	cmpx	%rcx , %r10		/* {1,5} */
	cmpx	%rdx , %r11		/* {2,6} */
	cmpx	%rcx , %r9		/* {1,4} */
	cmpx	%r8  , %r11		/* {3,6} */
	cmpx	%rdx , %r9		/* {2,4} */
	cmpx	%r8  , %r10		/* {3,5} */
	cmpx	%r8  , %r9		/* {3,4} */

	movq	%rax ,  0(%rsi)		/* v[0] */
	movq	%rcx ,  8(%rsi)		/* v[1] */
	movq	%rdx , 16(%rsi)		/* v[2] */
	movq	%r8  , 24(%rsi)		/* v[3] */
	movq	%r9  , 32(%rsi)		/* v[4] */
	movq	%r10 , 40(%rsi)		/* v[5] */
	movq	%r11 , 48(%rsi)		/* v[6] */
	movq	%rbx , 56(%rsi)		/* v[7] */

	addq	$64, %rsi
	decq	%rdi
	jnz	.Lgroup

.Ldone:
	popq	%rbp
	popq	%rbx
	ret

	.size	sort8, .-sort8

	.section	.note.GNU-stack,"",@progbits
