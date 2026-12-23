	.text
	.globl scal
	.type scal, @function
scal:
	# void scal(long n, double a, double *x)
	# rdi = n, xmm0 = a, rsi = x

	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14

	movq	%rdi, %r12		# r12 = n
	movq	%rsi, %r13		# r13 = x pointer

	# Broadcast a from xmm0 to ymm0
	vmovddup	%xmm0, %xmm1		# xmm1 = {a, a}
	vinsertf128 $1, %xmm1, %xmm1, %ymm0	# ymm0 = {a, a, a, a}

	# Compute n / 4 and n % 4
	movq	%r12, %rax
	movq	$4, %rcx
	divq	%rcx			# rax = n/4, rdx = n%4
	movq	%rax, %rbx		# rbx = number of full 4-groups
	movq	%rdx, %r11		# r11 = remaining elements (0-3)

	# Process full groups of 4 doubles (32 bytes each)
	movq	$0, %r14
.Lfull_loop:
	cmpq	%r14, %rbx
	jge	.Ldone_full
	vmovupd	32*(%r13, %r14, 1), %ymm1
	vmulpd	%ymm0, %ymm1, %ymm1
	vmovupd	%ymm1, 32*(%r13, %r14, 1)
	addq	$1, %r14
	jmp	.Lfull_loop
.Ldone_full:

	# Process remaining elements (r11 of them)
	# r14 = x + rbx * 32
	movq	%r13, %r14
	movq	%rbx, %rax
	leaq	(%r14, %rax, 32), %r14

	movq	%r11, %rax
	movq	$0, %rcx
.Ltail_loop:
	cmpq	%rcx, %rax
	jge	.Ldone_tail
	vmovsd	8*(%r14, %rcx, 1), %xmm1
	vmulpd	%xmm0, %xmm1, %xmm1
	vmovsd	%xmm1, 8*(%r14, %rcx, 1)
	addq	$1, %rcx
	jmp	.Ltail_loop
.Ldone_tail:

	popq	%r14
	popq	%r13
	popq	%rbx
	popq	%rbp
	ret
	.size scal, .-scal
