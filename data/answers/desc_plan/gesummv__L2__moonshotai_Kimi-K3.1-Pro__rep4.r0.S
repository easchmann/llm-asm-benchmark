	.text
	.globl	gesummv
	.type	gesummv, @function
gesummv:
	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	/* Preserve arguments and set up persistent loop state. */
	movq	%rdi, %r12			/* n */
	leaq	0(,%rdi,8), %rbp		/* row stride = 8*n */
	movq	%rsi, %r13			/* current A row */
	movq	%rdx, %r14			/* current B row */
	movq	%r8, %r15			/* x */
	movq	%r9, %rbx			/* current y element */
	movq	%rdi, %r10			/* rows remaining */
	movq	%rdi, %r8
	andq	$-4, %r8			/* n4 = n rounded down to a multiple of 4 */
	vmovapd	%xmm0, %xmm14			/* alpha */
	vmovapd	%xmm1, %xmm15			/* beta */

	.p2align	4
.Lrow_loop:
	vxorpd	%ymm0, %ymm0, %ymm0		/* A dot-product accumulator */
	vxorpd	%ymm1, %ymm1, %ymm1		/* B dot-product accumulator */
	xorl	%eax, %eax			/* j = 0 */

	.p2align	4
.Lvector_loop:
	cmpq	%r8, %rax
	jae	.Lreduce

	vmovupd	(%r15,%rax,8), %ymm2		/* x[j:j+4] */

	vmovupd	(%r13,%rax,8), %ymm3
	vmulpd	%ymm2, %ymm3, %ymm3
	vaddpd	%ymm3, %ymm0, %ymm0

	vmovupd	(%r14,%rax,8), %ymm3
	vmulpd	%ymm2, %ymm3, %ymm3
	vaddpd	%ymm3, %ymm1, %ymm1

	addq	$4, %rax
	jmp	.Lvector_loop

.Lreduce:
	/* Reduce YMM0 to the scalar A sum in XMM4. */
	vextractf128	$1, %ymm0, %xmm2
	vaddpd	%xmm2, %xmm0, %xmm4
	vunpckhpd	%xmm4, %xmm4, %xmm2
	vaddsd	%xmm2, %xmm4, %xmm4

	/* Reduce YMM1 to the scalar B sum in XMM5. */
	vextractf128	$1, %ymm1, %xmm2
	vaddpd	%xmm2, %xmm1, %xmm5
	vunpckhpd	%xmm5, %xmm5, %xmm2
	vaddsd	%xmm2, %xmm5, %xmm5

	/* Handle the remaining zero to three elements. */
	cmpq	%r12, %rax
	jae	.Lstore

	.p2align	4
.Lscalar_tail:
	vmovsd	(%r15,%rax,8), %xmm2

	vmovsd	(%r13,%rax,8), %xmm3
	vmulsd	%xmm2, %xmm3, %xmm3
	vaddsd	%xmm3, %xmm4, %xmm4

	vmovsd	(%r14,%rax,8), %xmm3
	vmulsd	%xmm2, %xmm3, %xmm3
	vaddsd	%xmm3, %xmm5, %xmm5

	incq	%rax
	cmpq	%r12, %rax
	jb	.Lscalar_tail

.Lstore:
	vmulsd	%xmm14, %xmm4, %xmm4
	vmulsd	%xmm15, %xmm5, %xmm5
	vaddsd	%xmm5, %xmm4, %xmm4
	vmovsd	%xmm4, (%rbx)

	addq	%rbp, %r13
	addq	%rbp, %r14
	addq	$8, %rbx
	decq	%r10
	jnz	.Lrow_loop

	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret
	.size	gesummv, .-gesummv

	.section	.note.GNU-stack,"",@progbits
