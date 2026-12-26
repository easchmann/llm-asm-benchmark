	.globl axpy
	.type axpy, @function

axpy:
	pushq	%rbx
	pushq	%r12
	pushq	%r13

	movq	%rdi, %r12		# r12 = n
	movq	%rsi, %r13		# r13 = x
	movq	%rdx, %rbx		# rbx = y

	vpbroadcastsd	%xmm0, %ymm0	# ymm0 = {a, a, a, a}

	# Main loop: process 4 doubles at a time
.Lmain_loop:
	cmpq	$4, %r12
	jl		.Ltail
	vmovupd	(%r13), %ymm1		# ymm1 = x[i..i+3]
	vmulpd	%ymm0, %ymm1, %ymm1	# ymm1 = a * x[i..i+3]
	vmovupd	(%rbx), %ymm2		# ymm2 = y[i..i+3]
	vaddpd	%ymm1, %ymm2, %ymm2	# ymm2 = y[i..i+3] + a*x[i..i+3]
	vmovupd	%ymm2, (%rbx)		# store result back to y
	addq	$32, %r13
	addq	$32, %rbx
	subq	$4, %r12
	jmp	.Lmain_loop

	# Tail: process remaining 1-3 elements
.Ltail:
	testq	%r12, %r12
	jle		.Ldone
.Ltail_loop:
	movsd	(%r13), %xmm1
	mulsd	%xmm0, %xmm1
	addsd	%xmm1, (%rbx)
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
