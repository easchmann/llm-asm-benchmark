	.globl axpy
	.type axpy, @function

axpy:
	pushq	%rbx
	pushq	%r12
	pushq	%r13

	movq	%rdi, %r12		# r12 = n
	movq	%rsi, %r13		# r13 = x
	movq	%rdx, %rbx		# rbx = y

	# Broadcast 'a' (in xmm0) to ymm0: {a, a, a, a}
	vmovsd	%xmm0, %ymm0	# ymm0 = {a, 0, 0, 0}
	vshufpd	$0, %ymm0, %ymm0	# ymm0 = {a, a, a, a}

	# Main loop: process 4 doubles at a time
.Lmain_loop:
	cmpq	$4, %r12
	jl		.Ltail
	vmovupd	(%r13), %ymm1
	vmulpd	%ymm0, %ymm1, %ymm1
	vmovupd	(%rbx), %ymm2
	vaddpd	%ymm1, %ymm2, %ymm2
	vmovupd	%ymm2, (%rbx)
	addq	$32, %r13
	addq	$32, %rbx
	subq	$4, %r12
	jmp	.Lmain_loop

	# Tail: process remaining 1-3 elements
.Ltail:
	testq	%r12, %r12
	jle		.Ldone
.Ltail_loop:
	vmovsd	(%r13), %xmm1
	vmulsd	%xmm0, %xmm1, %xmm1
	vmovsd	(%rbx), %xmm2
	vaddsd	%xmm1, %xmm2, %xmm2
	vmovsd	%xmm2, (%rbx)
	addq	$8, %r13
	addq	$8, %rbx
	decq	%r12
	jne		.Ltail_loop

.Ldone:
	vzeroupper
	popq	%r13
	popq	%r12
	popq	%rbx
	ret

	.size axpy, .-axpy
