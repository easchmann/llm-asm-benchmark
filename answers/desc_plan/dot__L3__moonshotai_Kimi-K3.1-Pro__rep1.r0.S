	.text
	.globl	dot
	.type	dot, @function
dot:
	xorl	%ecx, %ecx

	vxorpd	%ymm0, %ymm0, %ymm0
	vxorpd	%ymm1, %ymm1, %ymm1
	vxorpd	%ymm2, %ymm2, %ymm2
	vxorpd	%ymm3, %ymm3, %ymm3

	movq	%rdi, %rax
	andq	$-16, %rax

.Lloop16:
	cmpq	%rax, %rcx
	jae	.Lloop16_done

	vmovupd	(%rsi,%rcx,8), %ymm4
	vmovupd	(%rdx,%rcx,8), %ymm5
	vmulpd	%ymm5, %ymm4, %ymm4
	vaddpd	%ymm4, %ymm0, %ymm0

	vmovupd	32(%rsi,%rcx,8), %ymm4
	vmovupd	32(%rdx,%rcx,8), %ymm5
	vmulpd	%ymm5, %ymm4, %ymm4
	vaddpd	%ymm4, %ymm1, %ymm1

	vmovupd	64(%rsi,%rcx,8), %ymm4
	vmovupd	64(%rdx,%rcx,8), %ymm5
	vmulpd	%ymm5, %ymm4, %ymm4
	vaddpd	%ymm4, %ymm2, %ymm2

	vmovupd	96(%rsi,%rcx,8), %ymm4
	vmovupd	96(%rdx,%rcx,8), %ymm5
	vmulpd	%ymm5, %ymm4, %ymm4
	vaddpd	%ymm4, %ymm3, %ymm3

	addq	$16, %rcx
	jmp	.Lloop16

.Lloop16_done:
	movq	%rdi, %rax
	andq	$-4, %rax

.Lloop4:
	cmpq	%rax, %rcx
	jae	.Lloop4_done

	vmovupd	(%rsi,%rcx,8), %ymm4
	vmovupd	(%rdx,%rcx,8), %ymm5
	vmulpd	%ymm5, %ymm4, %ymm4
	vaddpd	%ymm4, %ymm0, %ymm0

	addq	$4, %rcx
	jmp	.Lloop4

.Lloop4_done:
	vaddpd	%ymm1, %ymm0, %ymm0
	vaddpd	%ymm3, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0

	vextractf128	$1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0
	vunpckhpd	%xmm0, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0

.Ltail:
	cmpq	%rdi, %rcx
	jae	.Ldone

	vmovsd	(%rsi,%rcx,8), %xmm2
	vmulsd	(%rdx,%rcx,8), %xmm2, %xmm2
	vaddsd	%xmm2, %xmm0, %xmm0

	incq	%rcx
	jmp	.Ltail

.Ldone:
	vzeroupper
	ret
	.size	dot, .-dot

	.section	.note.GNU-stack,"",@progbits
