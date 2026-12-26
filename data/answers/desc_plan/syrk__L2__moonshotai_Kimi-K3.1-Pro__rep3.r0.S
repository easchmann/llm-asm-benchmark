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

	/* Preserve alpha and beta while XMM0 is used as the accumulator. */
	vmovapd	%xmm0, %xmm14
	vmovapd	%xmm1, %xmm15

	/* Save arguments and precompute row strides. */
	movq	%rdi, %r12		/* n */
	movq	%rsi, %r13		/* m */
	movq	%rdx, %r14		/* C */
	movq	%rcx, %r15		/* A */
	leaq	0(,%r13,8), %rbx	/* A row stride: 8*m */
	leaq	0(,%r12,8), %rbp	/* C row stride: 8*n */

	movq	%r13, %rcx
	andq	$-4, %rcx		/* m rounded down to a multiple of 4 */

	xorl	%r8d, %r8d		/* i = 0 */
	movq	%r15, %r11		/* &A[i,0] */
	movq	%r14, %rsi		/* &C[i,0] */

.Lrow_loop:
	xorl	%r9d, %r9d		/* j = 0 */
	movq	%r15, %rdi		/* &A[j,0], initially row 0 */
	movq	%rsi, %rdx		/* &C[i,j] */

.Lcolumn_loop:
	xorl	%r10d, %r10d		/* k = 0 */
	vxorpd	%ymm0, %ymm0, %ymm0	/* four-lane dot-product accumulator */

.Lvector_loop:
	cmpq	%rcx, %r10
	jge	.Lreduce

	vmovupd	(%r11,%r10,8), %ymm1
	vmovupd	(%rdi,%r10,8), %ymm2
	vmulpd	%ymm2, %ymm1, %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0

	addq	$4, %r10
	jmp	.Lvector_loop

.Lreduce:
	/* Reduce the four vector lanes to the low scalar lane of XMM0. */
	vextractf128	$1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0
	vunpckhpd	%xmm0, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0

.Lscalar_loop:
	cmpq	%r13, %r10
	jge	.Lupdate

	vmovsd	(%r11,%r10,8), %xmm1
	vmulsd	(%rdi,%r10,8), %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0

	incq	%r10
	jmp	.Lscalar_loop

.Lupdate:
	/* C(i,j) = alpha * dot + beta * C(i,j). */
	vmulsd	%xmm14, %xmm0, %xmm0
	vmovsd	(%rdx), %xmm2
	vmulsd	%xmm15, %xmm2, %xmm2
	vaddsd	%xmm2, %xmm0, %xmm0
	vmovsd	%xmm0, (%rdx)

	addq	%rbx, %rdi		/* advance to A row j+1 */
	addq	$8, %rdx		/* advance to C(i,j+1) */
	incq	%r9
	cmpq	%r8, %r9
	jle	.Lcolumn_loop		/* continue while j <= i */

	addq	%rbx, %r11		/* advance to A row i+1 */
	addq	%rbp, %rsi		/* advance to C row i+1 */
	incq	%r8
	cmpq	%r12, %r8
	jl	.Lrow_loop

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
