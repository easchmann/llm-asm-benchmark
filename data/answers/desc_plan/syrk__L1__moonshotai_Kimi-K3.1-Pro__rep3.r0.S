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

	/* Preserve the arguments and set up row strides. */
	movq	%rdi, %r14			/* n */
	movq	%rsi, %r15			/* m */
	leaq	0(,%rsi,8), %rbx		/* A row stride: 8*m */
	leaq	0(,%rdi,8), %rbp		/* C row stride: 8*n */
	movq	%rdx, %r12			/* C row i */
	movq	%rcx, %r13			/* original A base */
	movq	%rcx, %r11			/* A row i */

	movq	%rsi, %rdx
	andq	$-4, %rdx			/* k4 = m rounded down to a multiple of 4 */

	xorl	%r8d, %r8d			/* i = 0 */

.Louter_loop:
	xorl	%r9d, %r9d			/* j = 0 */
	movq	%r13, %rsi			/* A row j = A base */
	movq	%r12, %rdi			/* current C[i][j] */

.Lmiddle_loop:
	vxorpd	%ymm2, %ymm2, %ymm2		/* dot-product accumulator */
	xorl	%eax, %eax			/* k = 0 */

.Lvector_loop:
	cmpq	%rdx, %rax
	jae	.Lreduce
	vmovupd	(%r11,%rax,8), %ymm3
	vmulpd	(%rsi,%rax,8), %ymm3, %ymm3
	vaddpd	%ymm3, %ymm2, %ymm2
	addq	$4, %rax
	jmp	.Lvector_loop

.Lreduce:
	vextractf128 $1, %ymm2, %xmm3
	vaddpd	%xmm3, %xmm2, %xmm2		/* two partial sums remain */
	vunpckhpd %xmm2, %xmm2, %xmm3
	vaddsd	%xmm3, %xmm2, %xmm2		/* scalar dot-product sum */

.Lscalar_tail:
	cmpq	%r15, %rax
	jae	.Lupdate_c
	vmovsd	(%r11,%rax,8), %xmm3
	vmulsd	(%rsi,%rax,8), %xmm3, %xmm3
	vaddsd	%xmm3, %xmm2, %xmm2
	incq	%rax
	jmp	.Lscalar_tail

.Lupdate_c:
	vmovsd	(%rdi), %xmm4
	vmulsd	%xmm1, %xmm4, %xmm4		/* beta * C[i][j] */
	vmulsd	%xmm0, %xmm2, %xmm2		/* alpha * dot product */
	vaddsd	%xmm2, %xmm4, %xmm4
	vmovsd	%xmm4, (%rdi)

	addq	$8, %rdi			/* next C column */
	addq	%rbx, %rsi			/* next A row j */
	incq	%r9
	cmpq	%r8, %r9
	jle	.Lmiddle_loop			/* continue while j <= i */

	addq	%rbx, %r11			/* next A row i */
	addq	%rbp, %r12			/* next C row i */
	incq	%r8
	cmpq	%r14, %r8
	jl	.Louter_loop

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
