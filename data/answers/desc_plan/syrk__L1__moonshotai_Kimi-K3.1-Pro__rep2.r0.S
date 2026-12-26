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

	/* Save arguments and strides. */
	movq	%rdi, %r14		/* r14 = n */
	movq	%rsi, %r15		/* r15 = m */
	movq	%rdx, %rbx		/* rbx = C */
	movq	%rcx, %rbp		/* rbp = A */

	movq	%r15, %r10
	shlq	$3, %r10		/* r10 = 8*m */
	movq	%r14, %r11
	shlq	$3, %r11		/* r11 = 8*n */

	movq	%r15, %rcx
	andq	$-4, %rcx		/* rcx = m rounded down to a multiple of 4 */

	vmovapd	%xmm0, %xmm8		/* alpha */
	vmovapd	%xmm1, %xmm9		/* beta */

	xorl	%r12d, %r12d		/* i = 0 */
	movq	%rbp, %r13		/* A_i = A */
	movq	%rbx, %r8		/* C_row = C */

.Louter_loop:
	xorl	%r9d, %r9d		/* j = 0 */
	movq	%rbp, %rsi		/* A_j = A */
	movq	%r8, %rdi		/* address of C[i][0] */

.Linner_loop:
	vxorpd	%ymm0, %ymm0, %ymm0
	xorl	%eax, %eax		/* k = 0 */

	cmpq	%rcx, %rax
	jae	.Lreduce

.Lvector_loop:
	vmovupd	(%r13,%rax,8), %ymm1
	vmovupd	(%rsi,%rax,8), %ymm2
	vmulpd	%ymm2, %ymm1, %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0
	addq	$4, %rax
	cmpq	%rcx, %rax
	jb	.Lvector_loop

.Lreduce:
	vextractf128	$1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0
	vpermilpd	$1, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0

	/* Scalar tail for k = m4 through m-1. */
.Ltail_test:
	cmpq	%r15, %rax
	jae	.Lupdate
	vmovsd	(%r13,%rax,8), %xmm1
	vmovsd	(%rsi,%rax,8), %xmm2
	vmulsd	%xmm2, %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	incq	%rax
	jmp	.Ltail_test

.Lupdate:
	vmovsd	(%rdi), %xmm1
	vmulsd	%xmm9, %xmm1, %xmm1	/* beta * C[i][j] */
	vmulsd	%xmm8, %xmm0, %xmm0	/* alpha * dot product */
	vaddsd	%xmm0, %xmm1, %xmm1
	vmovsd	%xmm1, (%rdi)

	addq	$8, %rdi
	addq	%r10, %rsi		/* next row of A */
	incq	%r9
	cmpq	%r12, %r9
	jle	.Linner_loop		/* continue while j <= i */

	addq	%r10, %r13		/* next A_i */
	addq	%r11, %r8		/* next C row */
	incq	%r12
	cmpq	%r14, %r12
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
