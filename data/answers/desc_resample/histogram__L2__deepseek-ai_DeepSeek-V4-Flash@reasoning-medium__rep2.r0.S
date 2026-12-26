/* call-id: 400783 */
	.text
	.globl histogram
	.type histogram, @function
histogram:
	/* Save callee-saved registers we use */
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	/* Load arguments into callee-saved registers */
	movq	%rdi, %r12		/* r12 = n   */
	movq	%rsi, %r13		/* r13 = data */
	movq	%rdx, %r14		/* r14 = nbins */
	movq	%rcx, %rbx		/* rbx = hist */

	/* Zero the hist array (nbins elements of 8 bytes) */
	movq	%rbx, %rdi		/* destination */
	movq	%r14, %rcx		/* count = nbins */
	xorl	%eax, %eax		/* value 0 */
	rep stosq			/* write zeros */

	/* Prepare main loop:
	   r15 = n (original), rdx = n/4, r15 = n%4, rcx = i = 0 */
	movq	%r12, %r15
	movq	%r15, %rdx
	shrq	$2, %rdx		/* rdx = floor(n/4) */
	andq	$3, %r15		/* r15 = n % 4 */
	xorl	%ecx, %ecx		/* i = 0 */

	testq	%rdx, %rdx
	jz	.Lremainder

	/* Process 4 elements per iteration */
.Lunroll4:
	movq	(%r13,%rcx,8), %rax	/* data[i]   */
	incq	(%rbx,%rax,8)
	movq	8(%r13,%rcx,8), %rax	/* data[i+1] */
	incq	(%rbx,%rax,8)
	movq	16(%r13,%rcx,8), %rax	/* data[i+2] */
	incq	(%rbx,%rax,8)
	movq	24(%r13,%rcx,8), %rax	/* data[i+3] */
	incq	(%rbx,%rax,8)
	addq	$4, %rcx
	decq	%rdx
	jnz	.Lunroll4

	/* Handle remaining 0..3 elements */
.Lremainder:
	testq	%r15, %r15
	jz	.Ldone
.Lremloop:
	movq	(%r13,%rcx,8), %rax
	incq	(%rbx,%rax,8)
	incq	%rcx
	decq	%r15
	jnz	.Lremloop

.Ldone:
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret

	.size histogram, .-histogram
