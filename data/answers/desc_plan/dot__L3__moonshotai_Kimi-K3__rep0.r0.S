	.text
	.globl	dot
	.type	dot, @function
dot:
	# rdi = n (>= 1), rsi = x, rdx = y
	vxorpd	%ymm0, %ymm0, %ymm0
	vxorpd	%ymm1, %ymm1, %ymm1
	vxorpd	%ymm2, %ymm2, %ymm2
	vxorpd	%ymm3, %ymm3, %ymm3

	movq	%rdi, %rax
	shrq	$4, %rax		# rax = n / 16  (n >= 1, logical shift is fine)
	movl	%edi, %ecx
	andl	$15, %ecx		# rcx = n % 16

	testq	%rax, %rax
	je	.Ltail4

	# Main loop: 16 doubles per iteration, 4 independent accumulators
.Lmain:
	vmovupd	(%rsi), %ymm4
	vmulpd	(%rdx), %ymm4, %ymm4
	vaddpd	%ymm4, %ymm0, %ymm0

	vmovupd	32(%rsi), %ymm5
	vmulpd	32(%rdx), %ymm5, %ymm5
	vaddpd	%ymm5, %ymm1, %ymm1

	vmovupd	64(%rsi), %ymm6
	vmulpd	64(%rdx), %ymm6, %ymm6
	vaddpd	%ymm6, %ymm2, %ymm2

	vmovupd	96(%rsi), %ymm7
	vmulpd	96(%rdx), %ymm7, %ymm7
	vaddpd	%ymm7, %ymm3, %ymm3

	addq	$128, %rsi
	addq	$128, %rdx
	decq	%rax
	jne	.Lmain

	# Tail 1: 4-wide steps while rcx >= 4 (leaves rcx in 0..3)
.Ltail4:
	cmpq	$4, %rcx
	jb	.Lfold
	vmovupd	(%rsi), %ymm4
	vmulpd	(%rdx), %ymm4, %ymm4
	vaddpd	%ymm4, %ymm0, %ymm0
	addq	$32, %rsi
	addq	$32, %rdx
	subq	$4, %rcx
	jmp	.Ltail4

	# Fold the four accumulators and reduce horizontally into xmm0 lanes
.Lfold:
	vaddpd	%ymm1, %ymm0, %ymm0
	vaddpd	%ymm2, %ymm0, %ymm0
	vaddpd	%ymm3, %ymm0, %ymm0
	vextractf128	$1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0	# lane0 = a0+a2, lane1 = a1+a3
	vunpckhpd	%xmm0, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0	# total in low lane of xmm0

	# Tail 2: scalar loop for the final 0..3 elements
	testq	%rcx, %rcx
	je	.Ldone
.Lscalar:
	vmovsd	(%rsi), %xmm4
	vmulsd	(%rdx), %xmm4, %xmm4
	vaddsd	%xmm4, %xmm0, %xmm0
	addq	$8, %rsi
	addq	$8, %rdx
	decq	%rcx
	jne	.Lscalar

.Ldone:
	vzeroupper
	ret
	.size	dot, .-dot

	.section	.note.GNU-stack,"",@progbits
