	.text
	.globl	nrm2
	.type	nrm2, @function
nrm2:
	movq	%rdi, %rax		/* remaining element count */

	vxorpd	%ymm0, %ymm0, %ymm0
	vxorpd	%ymm1, %ymm1, %ymm1
	vxorpd	%ymm2, %ymm2, %ymm2
	vxorpd	%ymm3, %ymm3, %ymm3

	cmpq	$16, %rax
	jb	.Lcleanup_check

	.p2align 4
.Lmain_loop:
	vmovupd	0(%rsi), %ymm4
	vmulpd	%ymm4, %ymm4, %ymm4
	vaddpd	%ymm4, %ymm0, %ymm0

	vmovupd	32(%rsi), %ymm4
	vmulpd	%ymm4, %ymm4, %ymm4
	vaddpd	%ymm4, %ymm1, %ymm1

	vmovupd	64(%rsi), %ymm4
	vmulpd	%ymm4, %ymm4, %ymm4
	vaddpd	%ymm4, %ymm2, %ymm2

	vmovupd	96(%rsi), %ymm4
	vmulpd	%ymm4, %ymm4, %ymm4
	vaddpd	%ymm4, %ymm3, %ymm3

	addq	$128, %rsi
	subq	$16, %rax
	cmpq	$16, %rax
	jae	.Lmain_loop

.Lcleanup_check:
	cmpq	$4, %rax
	jb	.Lreduce

	.p2align 4
.Lcleanup_loop:
	vmovupd	(%rsi), %ymm4
	vmulpd	%ymm4, %ymm4, %ymm4
	vaddpd	%ymm4, %ymm0, %ymm0

	addq	$32, %rsi
	subq	$4, %rax
	cmpq	$4, %rax
	jae	.Lcleanup_loop

.Lreduce:
	vaddpd	%ymm1, %ymm0, %ymm0
	vaddpd	%ymm3, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0

	vextractf128	$1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0
	vunpckhpd	%xmm0, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0

	testq	%rax, %rax
	jz	.Lsqrt

	.p2align 4
.Lscalar_tail:
	vmovsd	(%rsi), %xmm1
	vmulsd	%xmm1, %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0

	addq	$8, %rsi
	subq	$1, %rax
	jnz	.Lscalar_tail

.Lsqrt:
	vsqrtsd	%xmm0, %xmm0, %xmm0
	vzeroupper
	ret
	.size	nrm2, .-nrm2

	.section	.note.GNU-stack,"",@progbits
