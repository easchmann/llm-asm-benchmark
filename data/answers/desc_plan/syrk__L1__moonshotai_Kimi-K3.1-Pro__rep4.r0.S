	.text
	.globl	syrk
	.type	syrk, @function
syrk:
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	/* Preserve the scalar arguments and capture the sizes. */
	vmovapd	%xmm0, %xmm14		/* alpha */
	vmovapd	%xmm1, %xmm15		/* beta */
	movq	%rdi, %r12		/* n */
	movq	%rsi, %r13		/* m */

	/* Row pointers and byte strides. */
	movq	%rcx, %r14		/* A[i] */
	movq	%rdx, %r15		/* C[i] */
	leaq	0(,%r13,8), %rdi	/* A row stride: 8*m */
	leaq	0(,%r12,8), %rsi	/* C row stride: 8*n */

	/* Byte limit for the four-wide vector portion of each dot product. */
	movq	%r13, %r10
	andq	$-4, %r10
	salq	$3, %r10

	xorl	%ebx, %ebx		/* i = 0 */

.Lrow:
	leaq	1(%rbx), %rbp		/* i+1 lower-triangle elements */
	movq	%rcx, %rdx		/* A[j], initially A[0] */
	movq	%r15, %r8		/* &C[i][0] */

.Lcolumn:
	vxorpd	%ymm0, %ymm0, %ymm0	/* vector dot-product accumulator */
	xorl	%eax, %eax		/* byte offset within the A rows */

	cmpq	%r10, %rax
	jae	.Lreduce

.Lvector_loop:
	vmovupd	(%r14,%rax), %ymm1
	vmovupd	(%rdx,%rax), %ymm2
	vmulpd	%ymm2, %ymm1, %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0
	addq	$32, %rax
	cmpq	%r10, %rax
	jb	.Lvector_loop

.Lreduce:
	/* Add the upper and lower 128-bit halves, then the two doubles. */
	vextractf128	$1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0
	vunpckhpd	%xmm0, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0

	/* rax is already at the first element not handled by the vector loop. */
	cmpq	%rdi, %rax
	jae	.Lupdate

.Lscalar_tail:
	vmovsd	(%r14,%rax), %xmm1
	vmulsd	(%rdx,%rax), %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	addq	$8, %rax
	cmpq	%rdi, %rax
	jb	.Lscalar_tail

.Lupdate:
	vmovsd	(%r8), %xmm2
	vmulsd	%xmm14, %xmm0, %xmm0	/* alpha * dot product */
	vmulsd	%xmm15, %xmm2, %xmm2	/* beta * old C[i][j] */
	vaddsd	%xmm2, %xmm0, %xmm0
	vmovsd	%xmm0, (%r8)

	addq	%rdi, %rdx		/* advance to A[j+1] */
	addq	$8, %r8			/* advance to C[i][j+1] */
	decq	%rbp
	jnz	.Lcolumn

	addq	%rdi, %r14		/* advance to A[i+1] */
	addq	%rsi, %r15		/* advance to C[i+1] */
	incq	%rbx
	cmpq	%r12, %rbx
	jb	.Lrow

	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret
	.size	syrk, .-syrk

	.section	.note.GNU-stack,"",@progbits
