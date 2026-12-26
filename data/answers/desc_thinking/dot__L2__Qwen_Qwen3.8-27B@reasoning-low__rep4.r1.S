	.text
	.globl	dot
	.type	dot, @function

dot:
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	%rdi, %r12		# r12 = n
	movq	%rsi, %r13		# r13 = x
	movq	%rdx, %r14		# r14 = y

	vxorpd	%ymm0, %ymm0, %ymm0
	vxorpd	%ymm1, %ymm1, %ymm1
	vxorpd	%ymm2, %ymm2, %ymm2
	vxorpd	%ymm3, %ymm3, %ymm3
	vxorpd	%ymm4, %ymm4, %ymm4	# scalar accumulator for remainder

	movq	%r12, %rbx
	shrq	$4, %rbx		# rbx = n / 16
	jz		.Lrem

.Lloop:
	vmovupd	(%r13), %ymm5
	vmovupd	32(%r13), %ymm6
	vmovupd	64(%r13), %ymm7
	vmovupd	96(%r13), %ymm8
	vmulpd	(%r14), %ymm5, %ymm5
	vmulpd	32(%r14), %ymm6, %ymm6
	vmulpd	64(%r14), %ymm7, %ymm7
	vmulpd	96(%r14), %ymm8, %ymm8
	vaddpd	%ymm5, %ymm0, %ymm0
	vaddpd	%ymm6, %ymm1, %ymm1
	vaddpd	%ymm7, %ymm2, %ymm2
	vaddpd	%ymm8, %ymm3, %ymm3
	addq	$128, %r13
	addq	$128, %r14
	decq	%rbx
	jnz		.Lloop

.Lrem:
	movq	%r12, %rbx
	andq	$15, %rbx		# rbx = n mod 16
	jz		.Lreduce

	movq	%rbx, %r15
.Lremloop:
	vmovsd	(%r13), %xmm5
	vmulsd	(%r14), %xmm5, %xmm5
	vaddsd	%xmm5, %xmm4, %xmm4
	addq	$8, %r13
	addq	$8, %r14
	decq	%r15
	jnz		.Lremloop

.Lreduce:
	vaddpd	%ymm1, %ymm0, %ymm0		# ymm0 = ymm0 + ymm1
	vaddpd	%ymm3, %ymm2, %ymm2		# ymm2 = ymm2 + ymm3
	vaddpd	%ymm2, %ymm0, %ymm0		# ymm0 = ymm0 + ymm2  => [a, b, c, d]
	vextractf128	$1, %ymm0, %xmm1		# xmm1 = [c, d]
	vaddpd	%xmm1, %xmm0, %xmm0		# xmm0 = [a+c, b+d]
	movhlps	%xmm0, %xmm1			# xmm1 = [b+d, b+d]
	vaddsd	%xmm1, %xmm0, %xmm0		# xmm0 = (a+c) + (b+d)
	vaddsd	%xmm4, %xmm0, %xmm0		# xmm0 += scalar remainder

	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret

	.size	dot, .-dot
