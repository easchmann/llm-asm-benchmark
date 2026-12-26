	.text
	.globl	lower_bound
	.type	lower_bound, @function

/* void lower_bound(long n, const long *sorted, long q,
                    const long *keys, long *idx)
   rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx          */

lower_bound:
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	pushq	%rdi			/* keep n at (%rsp) */

	cmpq	$4, %rdx
	jb	.Ltail

/* ---------------- 4 keys at a time ---------------- */
.Lbatch:
	movq	(%rcx), %r13		/* keys  */
	movq	8(%rcx), %r14
	movq	16(%rcx), %r15
	movq	24(%rcx), %rbx
	movq	%rsi, %r9		/* bases */
	movq	%rsi, %r10
	movq	%rsi, %r11
	movq	%rsi, %r12
	movq	(%rsp), %rdi		/* m = n  */
	cmpq	$1, %rdi
	jle	.Lb_fin

.Lb_loop:
	movq	%rdi, %rbp
	shrq	$1, %rbp		/* h = m / 2  (m > 1)  */
	subq	%rbp, %rdi		/* m -= h              */

	leaq	(%r9,%rbp,8), %rax
	cmpq	%r13, (%rax)		/* base[h] - key       */
	cmovl	%rax, %r9

	leaq	(%r10,%rbp,8), %rax
	cmpq	%r14, (%rax)
	cmovl	%rax, %r10

	leaq	(%r11,%rbp,8), %rax
	cmpq	%r15, (%rax)
	cmovl	%rax, %r11

	leaq	(%r12,%rbp,8), %rax
	cmpq	%rbx, (%rax)
	cmovl	%rax, %r12

	cmpq	$1, %rdi
	jg	.Lb_loop

.Lb_fin:
	xorl	%eax, %eax
	cmpq	%r13, (%r9)
	setl	%al
	subq	%rsi, %r9
	sarq	$3, %r9
	addq	%rax, %r9
	movq	%r9, (%r8)

	xorl	%eax, %eax
	cmpq	%r14, (%r10)
	setl	%al
	subq	%rsi, %r10
	sarq	$3, %r10
	addq	%rax, %r10
	movq	%r10, 8(%r8)

	xorl	%eax, %eax
	cmpq	%r15, (%r11)
	setl	%al
	subq	%rsi, %r11
	sarq	$3, %r11
	addq	%rax, %r11
	movq	%r11, 16(%r8)

	xorl	%eax, %eax
	cmpq	%rbx, (%r12)
	setl	%al
	subq	%rsi, %r12
	sarq	$3, %r12
	addq	%rax, %r12
	movq	%r12, 24(%r8)

	addq	$32, %rcx
	addq	$32, %r8
	subq	$4, %rdx
	cmpq	$4, %rdx
	jae	.Lbatch

/* ---------------- remaining 0..3 keys ---------------- */
.Ltail:
	testq	%rdx, %rdx
	jz	.Ldone
.Lt_loop:
	movq	(%rcx), %r13
	movq	%rsi, %r9
	movq	(%rsp), %rdi
	cmpq	$1, %rdi
	jle	.Lt_fin
.Lt_in:
	movq	%rdi, %rbp
	shrq	$1, %rbp
	subq	%rbp, %rdi
	leaq	(%r9,%rbp,8), %rax
	cmpq	%r13, (%rax)
	cmovl	%rax, %r9
	cmpq	$1, %rdi
	jg	.Lt_in
.Lt_fin:
	xorl	%eax, %eax
	cmpq	%r13, (%r9)
	setl	%al
	subq	%rsi, %r9
	sarq	$3, %r9
	addq	%rax, %r9
	movq	%r9, (%r8)

	addq	$8, %rcx
	addq	$8, %r8
	decq	%rdx
	jnz	.Lt_loop

.Ldone:
	popq	%rdi
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret

	.size	lower_bound, .-lower_bound
	.section	.note.GNU-stack,"",@progbits
