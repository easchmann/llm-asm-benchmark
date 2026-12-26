	.section .rodata
	.p2align 3
.LC_0_2:
	.double 0.2

	.text
	.globl jacobi2d
	.type jacobi2d, @function
jacobi2d:
	pushq	%rbx
	pushq	%r12

	# Execute two half-steps per original time step.
	addq	%rdi, %rdi

	# Keep n-1 in rsi.  Thus 8*n = 8 + 8*(n-1).
	decq	%rsi

	# First column not handled by the vector loop:
	# rax = 1 + ((n-2) & -4).
	leaq	-1(%rsi), %rax
	andq	$-4, %rax
	incq	%rax

	vbroadcastsd	.LC_0_2(%rip), %ymm15

.Lhalf_step:
	# rbx = source row 0, r10 = source row 1,
	# r12 = source row 2, r11 = destination row 1.
	movq	%rdx, %rbx
	leaq	8(%rdx,%rsi,8), %r10
	leaq	8(%r10,%rsi,8), %r12
	leaq	8(%rcx,%rsi,8), %r11
	movl	$1, %r8d			# i = 1

.Lrow_loop:
	movl	$1, %r9d			# j = 1
	cmpq	%rax, %r9
	jge	.Lscalar_test

.Lvector_loop:
	vmovupd	(%r10,%r9,8), %ymm0
	vaddpd	-8(%r10,%r9,8), %ymm0, %ymm0
	vaddpd	8(%r10,%r9,8), %ymm0, %ymm0
	vaddpd	(%r12,%r9,8), %ymm0, %ymm0
	vaddpd	(%rbx,%r9,8), %ymm0, %ymm0
	vmulpd	%ymm15, %ymm0, %ymm0
	vmovupd	%ymm0, (%r11,%r9,8)

	addq	$4, %r9
	cmpq	%rax, %r9
	jl	.Lvector_loop

.Lscalar_test:
	cmpq	%rsi, %r9
	jge	.Lnext_row

.Lscalar_loop:
	vmovsd	(%r10,%r9,8), %xmm0
	vaddsd	-8(%r10,%r9,8), %xmm0, %xmm0
	vaddsd	8(%r10,%r9,8), %xmm0, %xmm0
	vaddsd	(%r12,%r9,8), %xmm0, %xmm0
	vaddsd	(%rbx,%r9,8), %xmm0, %xmm0
	vmulsd	%xmm15, %xmm0, %xmm0
	vmovsd	%xmm0, (%r11,%r9,8)

	incq	%r9
	cmpq	%rsi, %r9
	jl	.Lscalar_loop

.Lnext_row:
	# Advance all four row pointers by 8*n bytes.
	leaq	8(%r10,%rsi,8), %r10
	leaq	8(%rbx,%rsi,8), %rbx
	leaq	8(%r12,%rsi,8), %r12
	leaq	8(%r11,%rsi,8), %r11

	incq	%r8
	cmpq	%rsi, %r8
	jl	.Lrow_loop

	xchgq	%rdx, %rcx
	decq	%rdi
	jne	.Lhalf_step

	popq	%r12
	popq	%rbx
	vzeroupper
	ret
	.size jacobi2d, .-jacobi2d

	.section .note.GNU-stack,"",@progbits
