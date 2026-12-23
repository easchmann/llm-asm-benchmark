	.text
	.globl	lower_bound
	.type	lower_bound,@function
lower_bound:
	pushq	%rbx
	movq	%rdx, %r9		/* r9 = q remaining; rdx is now scratch */

.Louter:
	testq	%r9, %r9
	jz	.Ldone

	movq	(%rcx), %rbx		/* key = keys[t] */
	movq	%rsi, %r10		/* first = sorted */
	movq	%rdi, %r11		/* count = n */

.Lsearch:
	testq	%r11, %r11
	jz	.Lstore

	movq	%r11, %rax
	shrq	$1, %rax		/* step = count >> 1 */
	leaq	(%r10,%rax,8), %rdx	/* it = first + step */

	cmpq	%rbx, (%rdx)		/* *it < key ? */
	jl	.Lright

	movq	%rax, %r11		/* count = step */
	jmp	.Lsearch

.Lright:
	leaq	8(%rdx), %r10		/* first = it + 1 */
	subq	%rax, %r11
	subq	$1, %r11		/* count -= step + 1 */
	jmp	.Lsearch

.Lstore:
	movq	%r10, %rax
	subq	%rsi, %rax
	sarq	$3, %rax		/* idx = first - sorted */
	movq	%rax, (%r8)

	addq	$8, %rcx
	addq	$8, %r8
	subq	$1, %r9
	jmp	.Louter

.Ldone:
	popq	%rbx
	ret
	.size	lower_bound, .-lower_bound
	.section	.note.GNU-stack,"",@progbits
