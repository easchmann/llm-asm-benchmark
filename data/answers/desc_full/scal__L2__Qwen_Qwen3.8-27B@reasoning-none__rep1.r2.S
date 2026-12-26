	.text
	.globl scal
	.type scal, @function
scal:
	# void scal(long n, double a, double *x)
	# System V calling convention:
	#   rdi = n
	#   xmm0 = a
	#   rsi = x

	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14

	movq	%rdi, %r12		# r12 = n
	movq	%rsi, %r13		# r13 = x pointer
	vmovsd	%xmm0, %xmm1	# xmm1 = a

	# Broadcast a to ymm0: ymm0 = [a, a, a, a]
	# vmovddup broadcasts the low 64 bits to all 64-bit lanes in 128-bit
	vmovddup	%xmm1, %xmm2	# xmm2 = [a, a]
	# Now broadcast to ymm256: ymm0 = [a, a, a, a]
	# We can use vmovddup with 256-bit operand, or vinsertf128
	# vmovddup %xmm1, %ymm0 would broadcast to 256-bit directly
	vmovddup	%xmm1, %ymm0	# ymm0 = [a, a, a, a]

	# Compute n / 4 and n % 4
	movq	%r12, %rax
	movq	$4, %rcx
	divq	%rcx			# rax = n/4, rdx = n%4
	movq	%rax, %rbx		# rbx = number of full 4-groups
	movq	%rdx, %r11		# r11 = remaining elements (0-3)

	# Process full groups of 4 doubles (32 bytes each)
	# Use pointer arithmetic: advance r13 by 32 each iteration
	movq	$0, %r14
.Lfull_loop:
	cmpq	%r14, %rbx
	jge	.Ldone_full
	vmovupd	(%r13), %ymm1
	vmulpd	%ymm0, %ymm1, %ymm1
	vmovupd	%ymm1, (%r13)
	addq	$32, %r13
	addq	$1, %r14
	jmp	.Lfull_loop
.Ldone_full:

	# r13 now points to the start of the tail
	# Process remaining elements (r11 of them)
	movq	%r11, %rax
	movq	$0, %rcx
.Ltail_loop:
	cmpq	%rcx, %rax
	jge	.Ldone_tail
	vmovupd	(%r13), %xmm1
	vmulsd	%xmm0, %xmm1, %xmm1
	vmovsd	%xmm1, (%r13)
	addq	$8, %r13
	addq	$1, %rcx
	jmp	.Ltail_loop
.Ldone_tail:

	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret
	.size scal, .-scal
