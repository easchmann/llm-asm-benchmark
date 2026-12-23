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

	movq	%r12, %rax
	shr	%rax, 4			# n / 16 (double elements = 16 bytes each, 16*8=128 bytes = 8 AVX ymm registers)
	movq	%r12, %rbx
	movq	%rax, %r15
	salq	$4, %r15		# r15 = (n/16)*16

	# Load 'a' into all 8 ymm registers
	movsd	(%r13), %xmm0
	movddup	%xmm0, %xmm1
	movapd	%xmm1, %xmm2
	movapd	%xmm1, %xmm3
	movapd	%xmm1, %xmm4
	movapd	%xmm1, %xmm5
	movapd	%xmm1, %xmm6
	movapd	%xmm1, %xmm7
	movapd	%xmm1, %xmm8
	movapd	%xmm1, %xmm9
	movapd	%xmm1, %xmm10
	movapd	%xmm1, %xmm11
	movapd	%xmm1, %xmm12
	movapd	%xmm1, %xmm13
	movapd	%xmm1, %xmm14
	movapd	%xmm1, %xmm15

	movq	%r12, %rcx		# remaining elements
	movq	%r14, %rdi		# pointer to x
	salq	$3, %rdi		# rd1 = x * 8 (byte offset)

	# Main loop: process 16 doubles at a time
.Lloop:
	testq	%rcx, %rcx
	jle	.Ltail

	# Check if we have at least 16 elements
	cmpq	$16, %rcx
	jl	.Ltail

	vmovupd	(%rdi), %ymm0
	vmovupd	32(%rdi), %ymm1
	vmovupd	64(%rdi), %ymm2
	vmovupd	96(%rdi), %ymm3
	vmovupd	128(%rdi), %ymm4
	vmovupd	160(%rdi), %ymm5
	vmovupd	192(%rdi), %ymm6
	vmovupd	224(%rdi), %ymm7

	vmulpd	%xmm0, %ymm0, %ymm0
	vmulpd	%xmm0, %ymm1, %ymm1
	vmulpd	%xmm0, %ymm2, %ymm2
	vmulpd	%xmm0, %ymm3, %ymm3
	vmulpd	%xmm0, %ymm4, %ymm4
	vmulpd	%xmm0, %ymm5, %ymm5
	vmulpd	%xmm0, %ymm6, %ymm6
	vmulpd	%xmm0, %ymm7, %ymm7

	vmovupd	%ymm0, (%rdi)
	vmovupd	%ymm1, 32(%rdi)
	vmovupd	%ymm2, 64(%rdi)
	vmovupd	%ymm3, 96(%rdi)
	vmovupd	%ymm4, 128(%rdi)
	vmovupd	%ymm5, 160(%rdi)
	vmovupd	%ymm6, 192(%rdi)
	vmovupd	%ymm7, 224(%rdi)

	addq	$256, %rdi
	subq	$16, %rcx
	jmp	.Lloop

.Ltail:
	# Handle remaining elements one at a time
	testq	%rcx, %rcx
	jle	.Ldone

.Lscalar:
	vmovsd	(%rdi), %xmm0
	vmulsd	%xmm0, %xmm0, %xmm0
	vmovsd	%xmm0, (%rdi)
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
