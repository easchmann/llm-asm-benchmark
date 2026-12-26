	.text
	.globl	nrm2
	.type	nrm2, @function
nrm2:
	/* rdi = n, rsi = x */
	vxorpd	%ymm0, %ymm0, %ymm0	/* four independent accumulators */
	vxorpd	%ymm1, %ymm1, %ymm1
	vxorpd	%ymm2, %ymm2, %ymm2
	vxorpd	%ymm3, %ymm3, %ymm3

	movq	%rdi, %rax
	shrq	$4, %rax		/* number of 16-element blocks */
	je	.Ltail4
	.p2align	4
.Lloop16:
	vmovupd	(%rsi), %ymm4
	vmovupd	32(%rsi), %ymm5
	vmovupd	64(%rsi), %ymm6
	vmovupd	96(%rsi), %ymm7
	vmulpd	%ymm4, %ymm4, %ymm4
	vmulpd	%ymm5, %ymm5, %ymm5
	vmulpd	%ymm6, %ymm6, %ymm6
	vmulpd	%ymm7, %ymm7, %ymm7
	vaddpd	%ymm4, %ymm0, %ymm0
	vaddpd	%ymm5, %ymm1, %ymm1
	vaddpd	%ymm6, %ymm2, %ymm2
	vaddpd	%ymm7, %ymm3, %ymm3
	addq	$128, %rsi
	decq	%rax
	jne	.Lloop16

.Ltail4:
	movq	%rdi, %rcx
	andq	$15, %rcx
	shrq	$2, %rcx		/* remaining 4-element blocks (0..3) */
	je	.Lreduce
	.p2align	4
.Lloop4:
	vmovupd	(%rsi), %ymm4
	vmulpd	%ymm4, %ymm4, %ymm4
	vaddpd	%ymm4, %ymm0, %ymm0
	addq	$32, %rsi
	decq	%rcx
	jne	.Lloop4

.Lreduce:
	/* combine accumulators and reduce ymm0 to one scalar */
	vaddpd	%ymm1, %ymm0, %ymm0
	vaddpd	%ymm2, %ymm0, %ymm0
	vaddpd	%ymm3, %ymm0, %ymm0
	vextractf128	$1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0
	vunpckhpd	%xmm0, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0	/* low lane = full sum */

	movq	%rdi, %rcx
	andq	$3, %rcx		/* scalar remainder (0..3) */
	je	.Ldone
.Lloop1:
	vmovsd	(%rsi), %xmm1
	vmulsd	%xmm1, %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	addq	$8, %rsi
	decq	%rcx
	jne	.Lloop1

.Ldone:
	vsqrtsd	%xmm0, %xmm0, %xmm0
	vzeroupper
	ret
	.size	nrm2, .-nrm2
	.section	.note.GNU-stack,"",@progbits
