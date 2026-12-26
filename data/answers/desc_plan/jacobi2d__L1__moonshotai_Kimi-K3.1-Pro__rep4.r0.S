	.section	.rodata
	.p2align	3
.LC0:
	.double	0.2

	.text
	.globl	jacobi2d
	.type	jacobi2d, @function
jacobi2d:
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	%rdi, %r12		/* time steps remaining */
	leaq	-2(%rsi), %r13		/* m = n - 2 interior rows/columns */
	movq	%rsi, %r14
	salq	$3, %r14		/* row stride in bytes */
	movq	%rdx, %r15		/* source, initially A */
	movq	%rcx, %rbx		/* destination, initially B */

	vbroadcastsd	.LC0(%rip), %ymm15

.Ltime_loop:
	movl	$2, %r11d		/* two stencil passes per time step */

.Lpass_loop:
	leaq	8(%r15,%r14), %r8	/* source element (1,1) */
	leaq	8(%rbx,%r14), %r9	/* destination element (1,1) */
	movq	%r13, %r10		/* interior rows remaining */

.Lrow_loop:
	movq	%r8, %rax		/* source column cursor */
	movq	%r9, %rcx		/* destination column cursor */
	movq	%r13, %rdx		/* interior columns remaining */

.Lvector_test:
	cmpq	$4, %rdx
	jb	.Lscalar_test

	vmovupd	(%rax), %ymm0		/* center */
	vmovupd	-8(%rax), %ymm1		/* left */
	vaddpd	%ymm1, %ymm0, %ymm0
	vmovupd	8(%rax), %ymm1		/* right */
	vaddpd	%ymm1, %ymm0, %ymm0
	vmovupd	(%rax,%r14), %ymm1	/* down */
	vaddpd	%ymm1, %ymm0, %ymm0
	movq	%rax, %rsi
	subq	%r14, %rsi
	vmovupd	(%rsi), %ymm1		/* up */
	vaddpd	%ymm1, %ymm0, %ymm0
	vmulpd	%ymm15, %ymm0, %ymm0
	vmovupd	%ymm0, (%rcx)

	addq	$32, %rax
	addq	$32, %rcx
	subq	$4, %rdx
	jmp	.Lvector_test

.Lscalar_test:
	testq	%rdx, %rdx
	jz	.Lrow_done

.Lscalar_loop:
	vmovsd	(%rax), %xmm0		/* center */
	vmovsd	-8(%rax), %xmm1		/* left */
	vaddsd	%xmm1, %xmm0, %xmm0
	vmovsd	8(%rax), %xmm1		/* right */
	vaddsd	%xmm1, %xmm0, %xmm0
	vmovsd	(%rax,%r14), %xmm1	/* down */
	vaddsd	%xmm1, %xmm0, %xmm0
	movq	%rax, %rsi
	subq	%r14, %rsi
	vmovsd	(%rsi), %xmm1		/* up */
	vaddsd	%xmm1, %xmm0, %xmm0
	vmulsd	%xmm15, %xmm0, %xmm0
	vmovsd	%xmm0, (%rcx)

	addq	$8, %rax
	addq	$8, %rcx
	decq	%rdx
	jnz	.Lscalar_loop

.Lrow_done:
	addq	%r14, %r8
	addq	%r14, %r9
	decq	%r10
	jnz	.Lrow_loop

	xchgq	%r15, %rbx		/* interchange source and destination */
	decl	%r11d
	jnz	.Lpass_loop

	decq	%r12
	jnz	.Ltime_loop

	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret

	.size	jacobi2d, .-jacobi2d
	.section	.note.GNU-stack,"",@progbits
