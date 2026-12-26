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

	movq	%rdi, %r12		# tsteps remaining
	movq	%rdx, %r14		# current source base, initially A
	movq	%rcx, %r15		# current destination base, initially B

	leaq	(,%rsi,8), %r11		# row stride in bytes
	movq	%r11, %r8
	negq	%r8			# negative row stride

	leaq	-2(%rsi), %rbx		# n - 2: interior row/column count
	leaq	-1(%rsi), %r9		# scalar loop bound: j < n - 1

	# Vectors start at j = 1 and run while j < vector_bound.
	movq	%rbx, %r10
	andq	$-4, %r10
	incq	%r10			# 1 + ((n - 2) & ~3)

	vbroadcastsd	.LC0(%rip), %ymm1

.Ltime_loop:
	movq	$2, %r13		# A -> B, then B -> A

.Lpass_setup:
	# Start both row pointers at row 1. Row i is advanced by the stride.
	leaq	(%r14,%r11), %rax	# source row
	leaq	(%r15,%r11), %rdx	# destination row
	movq	%rbx, %rcx		# interior rows remaining

.Lrow_loop:
	movq	$1, %rsi		# j = 1

.Lvector_test:
	cmpq	%r10, %rsi
	jge	.Lscalar_test

	# rdi = &source[i*n + j]
	leaq	(%rax,%rsi,8), %rdi

	# Four adjacent columns, in the expression's original addition order:
	# ((((center + left) + right) + down) + up) * 0.2
	vmovupd	(%rdi), %ymm0
	vaddpd	-8(%rdi), %ymm0, %ymm0
	vaddpd	8(%rdi), %ymm0, %ymm0
	vaddpd	(%rdi,%r11), %ymm0, %ymm0
	vaddpd	(%rdi,%r8), %ymm0, %ymm0
	vmulpd	%ymm1, %ymm0, %ymm0
	vmovupd	%ymm0, (%rdx,%rsi,8)

	addq	$4, %rsi
	jmp	.Lvector_test

.Lscalar_test:
	cmpq	%r9, %rsi
	jge	.Lrow_done

	leaq	(%rax,%rsi,8), %rdi

	vmovsd	(%rdi), %xmm0
	vaddsd	-8(%rdi), %xmm0, %xmm0
	vaddsd	8(%rdi), %xmm0, %xmm0
	vaddsd	(%rdi,%r11), %xmm0, %xmm0
	vaddsd	(%rdi,%r8), %xmm0, %xmm0
	vmulsd	%xmm1, %xmm0, %xmm0
	vmovsd	%xmm0, (%rdx,%rsi,8)

	incq	%rsi
	jmp	.Lscalar_test

.Lrow_done:
	addq	%r11, %rax
	addq	%r11, %rdx
	decq	%rcx
	jnz	.Lrow_loop

	# Exchange source and destination for the other half-step.
	xchgq	%r14, %r15
	decq	%r13
	jnz	.Lpass_setup

	# Two exchanges have restored r14 = A and r15 = B.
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
