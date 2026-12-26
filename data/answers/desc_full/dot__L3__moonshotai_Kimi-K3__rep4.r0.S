	.text
	.globl	dot
	.type	dot, @function
dot:
	# rdi = n, rsi = x, rdx = y
	vxorpd	%ymm0, %ymm0, %ymm0	# vector accumulator = {0,0,0,0}

	movq	%rdi, %rcx
	shrq	$2, %rcx		# rcx = n / 4 (full 4-wide blocks)
	je	.Lreduce

.Lloop4:
	vmovupd	(%rsi), %ymm1
	vmulpd	(%rdx), %ymm1, %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0	# acc += x[i..i+3] * y[i..i+3]
	addq	$32, %rsi
	addq	$32, %rdx
	decq	%rcx
	jne	.Lloop4

.Lreduce:
	# horizontal sum of ymm0 into scalar in xmm0
	vextractf128	$1, %ymm0, %xmm1	# xmm1 = high half
	vaddpd	%xmm1, %xmm0, %xmm0
	vunpckhpd	%xmm0, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0

	andq	$3, %rdi		# remaining elements: n % 4
	je	.Ldone

.Ltail:
	vmovsd	(%rsi), %xmm1
	vmulsd	(%rdx), %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	addq	$8, %rsi
	addq	$8, %rdx
	decq	%rdi
	jne	.Ltail

.Ldone:
	vzeroupper
	ret
	.size	dot, .-dot

	.section	.note.GNU-stack,"",@progbits
