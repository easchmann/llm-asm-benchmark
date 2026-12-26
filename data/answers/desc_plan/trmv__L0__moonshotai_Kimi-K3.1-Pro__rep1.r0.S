	.text
	.globl	trmv
	.type	trmv, @function
trmv:
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14

	movq	%rdi, %r12		/* n */
	movq	%rdx, %r13		/* x */
	movq	%rcx, %r14		/* y */
	leaq	0(,%rdi,8), %rbp	/* row stride = 8*n */
	xorl	%ebx, %ebx		/* i = 0 */

.Lrow:
	leaq	1(%rbx), %r8		/* m = i + 1 */
	xorl	%r9d, %r9d		/* j = 0 */
	movq	%r8, %r10
	andq	$-4, %r10		/* vec_end = m rounded down to 4 */
	vxorpd	%xmm1, %xmm1, %xmm1	/* scalar accumulator = 0.0 */

	testq	%r10, %r10
	jz	.Ltail_test

	vxorpd	%ymm0, %ymm0, %ymm0	/* four vector partial sums */

.Lvector_loop:
	vmovupd	(%rsi,%r9,8), %ymm2
	vmovupd	(%r13,%r9,8), %ymm3
	vmulpd	%ymm3, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0
	addq	$4, %r9
	cmpq	%r10, %r9
	jb	.Lvector_loop

	/* Reduce the four partial sums to one double. */
	vextractf128	$1, %ymm0, %xmm2
	vaddpd	%xmm2, %xmm0, %xmm0
	vunpckhpd	%xmm0, %xmm0, %xmm2
	vaddsd	%xmm2, %xmm0, %xmm0
	vaddsd	%xmm0, %xmm1, %xmm1

.Ltail_test:
	cmpq	%r8, %r9
	jae	.Lstore

.Lscalar_loop:
	vmovsd	(%rsi,%r9,8), %xmm2
	vmulsd	(%r13,%r9,8), %xmm2, %xmm2
	vaddsd	%xmm2, %xmm1, %xmm1
	incq	%r9
	cmpq	%r8, %r9
	jb	.Lscalar_loop

.Lstore:
	vmovsd	%xmm1, (%r14,%rbx,8)
	addq	%rbp, %rsi		/* advance to the next matrix row */
	incq	%rbx
	cmpq	%r12, %rbx
	jb	.Lrow

	vzeroupper
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret
	.size	trmv, .-trmv

	.section	.note.GNU-stack,"",@progbits
