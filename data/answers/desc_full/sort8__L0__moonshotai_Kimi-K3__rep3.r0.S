/* void sort8(long n, long *a)
 *
 * rdi = n  (positive multiple of 8)
 * rsi = a  (n longs, sorted in place, one block of 8 at a time)
 *
 * Each block of 8 is loaded into 8 registers, sorted with the
 * fixed 19-comparator sorting network, then stored back.
 *
 * Register map for a block:
 *   v[0]=rax  v[1]=rcx  v[2]=rdx  v[3]=rbx
 *   v[4]=r8   v[5]=r9   v[6]=r10  v[7]=r11
 *   rbp = temporary for compare-exchange
 */

	.text
	.globl	sort8
	.type	sort8, @function

/* Compare-exchange two registers (signed 64-bit):
 * afterwards \ra = min(\ra,\rb), \rb = max(\ra,\rb). */
.macro CE ra rb
	movq	\ra, %rbp
	cmpq	\rb, \ra		/* compare \ra - \rb */
	cmovgq	\rb, \ra		/* if \ra > \rb: \ra = old \rb */
	cmovgq	%rbp, \rb		/* if \ra > \rb: \rb = old \ra */
.endm

sort8:
	pushq	%rbp
	pushq	%rbx
	testq	%rdi, %rdi
	jle	.Ldone			/* nothing to do if n <= 0 */

	.p2align 4
.Lloop:
	/* load v[0..7] */
	movq	0(%rsi),  %rax
	movq	8(%rsi),  %rcx
	movq	16(%rsi), %rdx
	movq	24(%rsi), %rbx
	movq	32(%rsi), %r8
	movq	40(%rsi), %r9
	movq	48(%rsi), %r10
	movq	56(%rsi), %r11

	/* the 19 comparators of NET, in order */
	CE	%rax, %rcx		/* {0,1} */
	CE	%rdx, %rbx		/* {2,3} */
	CE	%r8,  %r9		/* {4,5} */
	CE	%r10, %r11		/* {6,7} */
	CE	%rax, %rdx		/* {0,2} */
	CE	%rcx, %rbx		/* {1,3} */
	CE	%r8,  %r10		/* {4,6} */
	CE	%r9,  %r11		/* {5,7} */
	CE	%rcx, %rdx		/* {1,2} */
	CE	%r9,  %r10		/* {5,6} */
	CE	%rax, %r8		/* {0,4} */
	CE	%rbx, %r11		/* {3,7} */
	CE	%rcx, %r9		/* {1,5} */
	CE	%rdx, %r10		/* {2,6} */
	CE	%rcx, %r8		/* {1,4} */
	CE	%rbx, %r10		/* {3,6} */
	CE	%rdx, %r8		/* {2,4} */
	CE	%rbx, %r9		/* {3,5} */
	CE	%rbx, %r8		/* {3,4} */

	/* store v[0..7] back */
	movq	%rax, 0(%rsi)
	movq	%rcx, 8(%rsi)
	movq	%rdx, 16(%rsi)
	movq	%rbx, 24(%rsi)
	movq	%r8,  32(%rsi)
	movq	%r9,  40(%rsi)
	movq	%r10, 48(%rsi)
	movq	%r11, 56(%rsi)

	addq	$64, %rsi		/* advance a by 8 longs */
	subq	$8,  %rdi		/* n -= 8 */
	jne	.Lloop

.Ldone:
	popq	%rbx
	popq	%rbp
	ret
	.size	sort8, .-sort8

	.section	.note.GNU-stack,"",@progbits
