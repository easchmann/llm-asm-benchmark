	.text
	.globl scal
	.type scal, @function
scal:
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%r15
	pushq	%r14
	pushq	%r13
	pushq	%r12
	pushq	%rbx
	pushq	%rax
	subq	$16, %rsp
	andq	$-32, %rsp

	movq	%rdi, %r12		# n
	movq	%rsi, %r13		# a
	movq	%rdx, %r14		# x

	testq	%r12, %r12
	jle	.Ldone

	# Load 'a' into ymm0 (broadcast the double value into all 4 lanes)
	movsd	(%r13), %xmm0
	vbroadcastsd	%xmm0, %ymm0

	movq	%r12, %rcx		# remaining elements
	lea	(%r14), %rdi		# pointer to x

	# Main loop: process 4 doubles at a time (one ymm register)
.Lloop:
	testq	%rcx, %rcx
	jle	.Ltail

	cmpq	$4, %rcx
	jl	.Ltail

	vmovupd	(%rdi), %ymm1
	vmulpd	%ymm0, %ymm1, %ymm1
	vmovupd	%ymm1, (%rdi)

	addq	$32, %rdi
	subq	$4, %rcx
	jmp	.Lloop

.Ltail:
	# Handle remaining elements one at a time
	testq	%rcx, %rcx
	jle	.Ldone

.Lscalar:
	vmovsd	(%rdi), %xmm1
	vmulsd	%xmm0, %xmm1, %xmm1
	vmovsd	%xmm1, (%rdi)
	addq	$8, %rdi
	decq	%rcx
	jne	.Lscalar

.Ldone:
	addq	$16, %rsp
	popq	%rax
	popq	%rbx
	popq	%r12
	popq	%r13
	popq	%r14
	popq	%r15
	leave
	ret

	.size scal, .-scal
	.section .note.GNU-stack,"",@progbits
