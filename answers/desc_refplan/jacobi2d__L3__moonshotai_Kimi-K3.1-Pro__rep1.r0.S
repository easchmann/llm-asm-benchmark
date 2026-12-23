	.section .rodata
	.p2align 3
.LC0:
	.double 0.2

	.text
	.globl jacobi2d
	.type jacobi2d, @function
jacobi2d:
	pushq	%rbx
	pushq	%r12

	/* Each time step consists of an A->B and a B->A half-step. */
	addq	%rdi, %rdi
	vbroadcastsd	.LC0(%rip), %ymm15

.Lhalf_step:
	/* Row pointers initially address row 1 and its vertical neighbours. */
	leaq	(%rdx,%rsi,8), %r10	/* source row i */
	movq	%rdx, %rbx		/* source row i-1 */
	leaq	(%r10,%rsi,8), %r12	/* source row i+1 */
	leaq	(%rcx,%rsi,8), %r11	/* destination row i */

	/* There are n-2 interior rows; n >= 3, so this count is nonzero. */
	movq	%rsi, %r8
	subq	$2, %r8

.Lrow_loop:
	/* Vector columns end at 1 + ((n-2) & -4), exclusively. */
	movq	%rsi, %rax
	subq	$2, %rax
	andq	$-4, %rax
	addq	$1, %rax

	movl	$1, %r9d
	cmpq	%rax, %r9
	jge	.Lscalar_setup

.Lvector_loop:
	vmovupd	(%r10,%r9,8), %ymm0
	vaddpd	-8(%r10,%r9,8), %ymm0, %ymm0
	vaddpd	8(%r10,%r9,8), %ymm0, %ymm0
	vaddpd	(%rbx,%r9,8), %ymm0, %ymm0
	vaddpd	(%r12,%r9,8), %ymm0, %ymm0
	vmulpd	%ymm15, %ymm0, %ymm0
	vmovupd	%ymm0, (%r11,%r9,8)

	addq	$4, %r9
	cmpq	%rax, %r9
	jl	.Lvector_loop

.Lscalar_setup:
	/* rax is no longer needed as the vector bound; use n-1 instead. */
	leaq	-1(%rsi), %rax
	cmpq	%rax, %r9
	jge	.Lrow_advance

.Lscalar_loop:
	vmovsd	(%r10,%r9,8), %xmm0
	vaddsd	-8(%r10,%r9,8), %xmm0, %xmm0
	vaddsd	8(%r10,%r9,8), %xmm0, %xmm0
	vaddsd	(%rbx,%r9,8), %xmm0, %xmm0
	vaddsd	(%r12,%r9,8), %xmm0, %xmm0
	vmulsd	%xmm15, %xmm0, %xmm0
	vmovsd	%xmm0, (%r11,%r9,8)

	incq	%r9
	cmpq	%rax, %r9
	jl	.Lscalar_loop

.Lrow_advance:
	leaq	(%r10,%rsi,8), %r10
	leaq	(%rbx,%rsi,8), %rbx
	leaq	(%r12,%rsi,8), %r12
	leaq	(%r11,%rsi,8), %r11

	decq	%r8
	jnz	.Lrow_loop

	/* Exchange source and destination for the next half-step. */
	xchgq	%rdx, %rcx
	decq	%rdi
	jnz	.Lhalf_step

	popq	%r12
	popq	%rbx
	vzeroupper
	ret
	.size jacobi2d, .-jacobi2d

	.section .note.GNU-stack,"",@progbits
