	.section .rodata
	.p2align 3
.LC0:
	.double 0.2

	.text
	.globl jacobi2d
	.type jacobi2d, @function
jacobi2d:
	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	# Preserve the long-lived arguments in callee-saved registers.
	movq	%rdi, %r12		# remaining time steps
	movq	%rdx, %r14		# original A base
	movq	%rcx, %r15		# original B base

	movq	%rsi, %rbp
	shlq	$3, %rbp		# row stride: 8*n bytes

	leaq	-1(%rsi), %rbx		# L = n-1
	leaq	-2(%rsi), %r13		# interior width m = n-2
	andq	$-4, %r13
	incq	%r13			# Jtail = 1 + 4*floor(m/4)

	vbroadcastsd	.LC0(%rip), %ymm15

.Ltime_loop:
	# Each sweep uses RDI as its source base and RSI as its destination.
	# The pointer exchange after the first sweep selects B -> A.
	movq	%r14, %rdi
	movq	%r15, %rsi
	movl	$2, %edx

.Lsweep:
	movl	$1, %r8d		# i = 1
	leaq	(%rdi,%rbp,1), %r10	# source row 1
	leaq	(%rsi,%rbp,1), %r11	# destination row 1

.Lrow_loop:
	movq	%r10, %rax
	subq	%rbp, %rax		# source row i-1
	leaq	(%r10,%rbp,1), %rcx	# source row i+1

	movl	$1, %r9d		# j = 1
	cmpq	%r13, %r9
	jge	.Lscalar_test

.Lvector_loop:
	# Accumulate center, left, right, lower, then upper.
	vmovupd	(%r10,%r9,8), %ymm0
	vmovupd	-8(%r10,%r9,8), %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0
	vmovupd	8(%r10,%r9,8), %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0
	vmovupd	(%rcx,%r9,8), %ymm3
	vaddpd	%ymm3, %ymm0, %ymm0
	vmovupd	(%rax,%r9,8), %ymm4
	vaddpd	%ymm4, %ymm0, %ymm0

	vmulpd	%ymm15, %ymm0, %ymm0
	vmovupd	%ymm0, (%r11,%r9,8)

	addq	$4, %r9
	cmpq	%r13, %r9
	jl	.Lvector_loop

.Lscalar_test:
	cmpq	%rbx, %r9
	jge	.Lrow_done

.Lscalar_loop:
	vmovsd	(%r10,%r9,8), %xmm0
	vmovsd	-8(%r10,%r9,8), %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	vmovsd	8(%r10,%r9,8), %xmm2
	vaddsd	%xmm2, %xmm0, %xmm0
	vmovsd	(%rcx,%r9,8), %xmm3
	vaddsd	%xmm3, %xmm0, %xmm0
	vmovsd	(%rax,%r9,8), %xmm4
	vaddsd	%xmm4, %xmm0, %xmm0

	vmulsd	%xmm15, %xmm0, %xmm0
	vmovsd	%xmm0, (%r11,%r9,8)

	incq	%r9
	cmpq	%rbx, %r9
	jl	.Lscalar_loop

.Lrow_done:
	incq	%r8
	addq	%rbp, %r10
	addq	%rbp, %r11
	cmpq	%rbx, %r8
	jl	.Lrow_loop

	xchgq	%rdi, %rsi
	decl	%edx
	jnz	.Lsweep

	decq	%r12
	jnz	.Ltime_loop

	vzeroupper

	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret
	.size	jacobi2d, .-jacobi2d

	.section .note.GNU-stack,"",@progbits
