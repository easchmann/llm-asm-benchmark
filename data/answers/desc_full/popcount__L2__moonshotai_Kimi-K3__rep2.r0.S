	.section .rodata
	.p2align 5
.Lpopcount_lut:
	.byte	0, 1, 1, 2, 1, 2, 2, 3
	.byte	1, 2, 2, 3, 2, 3, 3, 4
	.byte	0, 1, 1, 2, 1, 2, 2, 3
	.byte	1, 2, 2, 3, 2, 3, 3, 4

.Lpopcount_mask:
	.quad	0x0f0f0f0f0f0f0f0f
	.quad	0x0f0f0f0f0f0f0f0f
	.quad	0x0f0f0f0f0f0f0f0f
	.quad	0x0f0f0f0f0f0f0f0f

	.text
	.p2align 4
	.globl	popcount
	.type	popcount, @function
popcount:
	vmovdqa	.Lpopcount_lut(%rip), %ymm6
	vmovdqa	.Lpopcount_mask(%rip), %ymm5
	vpxor	%ymm7, %ymm7, %ymm7
	movq	%rdi, %rcx

	cmpq	$4, %rcx
	jl	.Ltail

	.p2align 4
.Lloop4:
	vmovdqu	(%rsi), %ymm0

	vpand	%ymm5, %ymm0, %ymm1
	vpsrlw	$4, %ymm0, %ymm2
	vpand	%ymm5, %ymm2, %ymm2

	vpshufb	%ymm1, %ymm6, %ymm1
	vpshufb	%ymm2, %ymm6, %ymm2
	vpaddb	%ymm2, %ymm1, %ymm0

	vpsadbw	%ymm7, %ymm0, %ymm0
	vmovdqu	%ymm0, (%rdx)

	addq	$32, %rsi
	addq	$32, %rdx
	subq	$4, %rcx
	cmpq	$4, %rcx
	jge	.Lloop4

.Ltail:
	cmpq	$2, %rcx
	jl	.Ltail_one_check

	vmovdqu	(%rsi), %xmm0

	vpand	%xmm5, %xmm0, %xmm1
	vpsrlw	$4, %xmm0, %xmm2
	vpand	%xmm5, %xmm2, %xmm2

	vpshufb	%xmm1, %xmm6, %xmm1
	vpshufb	%xmm2, %xmm6, %xmm2
	vpaddb	%xmm2, %xmm1, %xmm0

	vpsadbw	%xmm7, %xmm0, %xmm0
	vmovdqu	%xmm0, (%rdx)

	addq	$16, %rsi
	addq	$16, %rdx
	subq	$2, %rcx

.Ltail_one_check:
	testq	%rcx, %rcx
	je	.Ldone

	vmovq	(%rsi), %xmm0

	vpand	%xmm5, %xmm0, %xmm1
	vpsrlw	$4, %xmm0, %xmm2
	vpand	%xmm5, %xmm2, %xmm2

	vpshufb	%xmm1, %xmm6, %xmm1
	vpshufb	%xmm2, %xmm6, %xmm2
	vpaddb	%xmm2, %xmm1, %xmm0

	vpsadbw	%xmm7, %xmm0, %xmm0
	vmovq	%xmm0, (%rdx)

.Ldone:
	vzeroupper
	ret

	.size	popcount, .-popcount
	.section .note.GNU-stack,"",@progbits
