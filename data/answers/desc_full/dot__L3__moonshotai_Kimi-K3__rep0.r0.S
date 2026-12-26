	.text
	.globl	dot
	.type	dot, @function
dot:
	vxorpd	%ymm0, %ymm0, %ymm0
	vxorpd	%ymm1, %ymm1, %ymm1
	vxorpd	%ymm2, %ymm2, %ymm2
	vxorpd	%ymm3, %ymm3, %ymm3

	movq	%rdi, %rax
	shrq	$4, %rax
	je	.Lvec4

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
	decq	%rax
	jne	.Lloop16

.Lvec4:
	movq	%rdi, %rax
	shrq	$2, %rax
	andq	$3, %rax
	je	.Ltail

.Lloop4:
	vmovupd	(%rsi), %ymm4
	vmulpd	(%rdx), %ymm4, %ymm4
	vaddpd	%ymm4, %ymm0, %ymm0
	addq	$32, %rsi
	addq	$32, %rdx
	decq	%rax
	jne	.Lloop4

.Ltail:
	andq	$3, %rdi
	je	.Lreduce

.Ltail_loop:
	vmovsd	(%rsi), %xmm4
	vmulsd	(%rdx), %xmm4, %xmm4
	vaddsd	%xmm4, %xmm0, %xmm0
	addq	$8, %rsi
	addq	$8, %rdx
	decq	%rdi
	jne	.Ltail_loop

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
