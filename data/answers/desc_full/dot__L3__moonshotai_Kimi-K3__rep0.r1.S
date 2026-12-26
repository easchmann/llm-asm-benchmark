	.text
	.globl	dot
	.type	dot, @function
dot:
	# rdi = n, rsi = x, rdx = y
	vxorpd	%ymm0, %ymm0, %ymm0	# accumulator 0
	vxorpd	%ymm1, %ymm1, %ymm1	# accumulator 1
	vxorpd	%ymm2, %ymm2, %ymm2	# accumulator 2
	vxorpd	%ymm3, %ymm3, %ymm3	# accumulator 3

	movq	%rdi, %rcx
	shrq	$4, %rcx		# count of 16-element blocks
	je	.Lvec4

	.p2align 4
.Lloop16:
	vmovupd	(%rsi), %ymm4
	vmovupd	32(%rsi), %ymm5
	vmovupd	64(%rsi), %ymm6
	vmovupd	96(%rsi), %ymm7
	vmulpd	(%rdx), %ymm4, %ymm4
	vmulpd	32(%rdx), %ymm5, %ymm5
	vmulpd	64(%rdx), %ymm6, %ymm6
	vmulpd	96(%rdx), %ymm7, %ymm7
	vaddpd	%ymm4, %ymm0, %ymm0
	vaddpd	%ymm5, %ymm1, %ymm1
	vaddpd	%ymm6, %ymm2, %ymm2
	vaddpd	%ymm7, %ymm3, %ymm3
	addq	$128, %rsi
	addq	$128, %rdx
	decq	%rcx
	jne	.Lloop16

.Lvec4:
	movq	%rdi, %rcx
	andq	$15, %rcx		# elements left after 16-blocks
	shrq	$2, %rcx		# number of full 4-element groups
	je	.Ltail

	.p2align 4
.Lloop4:
	vmovupd	(%rsi), %ymm4
	vmulpd	(%rdx), %ymm4, %ymm4
	vaddpd	%ymm4, %ymm0, %ymm0
	addq	$32, %rsi
	addq	$32, %rdx
	decq	%rcx
	jne	.Lloop4

.Ltail:
	movq	%rdi, %rcx
	andq	$3, %rcx		# remaining scalar elements
	je	.Lreduce

	.p2align 4
.Lloop1:
	vmovsd	(%rsi), %xmm4
	vmulsd	(%rdx), %xmm4, %xmm4
	vaddsd	%xmm4, %xmm0, %xmm0
	addq	$8, %rsi
	addq	$8, %rdx
	decq	%rcx
	jne	.Lloop1

.Lreduce:
	vaddpd	%ymm1, %ymm0, %ymm0
	vaddpd	%ymm3, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0
	vextractf128	$1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0
	vunpckhpd	%xmm0, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	vzeroupper
	ret
	.size	dot, .-dot

	.section	.note.GNU-stack,"",@progbits
