	.text
	.globl	gesummv
	.type	gesummv, @function
gesummv:
	movq	%rdi, %rax
	andq	$-4, %rax
	xorl	%r10d, %r10d

.Lrow_loop:
	vxorpd	%ymm2, %ymm2, %ymm2
	vxorpd	%ymm3, %ymm3, %ymm3
	xorl	%r11d, %r11d

.Lvector_loop:
	cmpq	%rax, %r11
	jae	.Lreduce

	vmovupd	(%r8,%r11,8), %ymm4

	vmovupd	(%rsi,%r11,8), %ymm5
	vmulpd	%ymm4, %ymm5, %ymm5
	vaddpd	%ymm5, %ymm2, %ymm2

	vmovupd	(%rdx,%r11,8), %ymm5
	vmulpd	%ymm4, %ymm5, %ymm5
	vaddpd	%ymm5, %ymm3, %ymm3

	addq	$4, %r11
	jmp	.Lvector_loop

.Lreduce:
	vextractf128	$1, %ymm2, %xmm4
	vaddpd	%xmm4, %xmm2, %xmm2
	vunpckhpd	%xmm2, %xmm2, %xmm4
	vaddsd	%xmm4, %xmm2, %xmm2

	vextractf128	$1, %ymm3, %xmm5
	vaddpd	%xmm5, %xmm3, %xmm3
	vunpckhpd	%xmm3, %xmm3, %xmm5
	vaddsd	%xmm5, %xmm3, %xmm3

.Lscalar_loop:
	cmpq	%rdi, %r11
	jge	.Lstore

	vmovsd	(%r8,%r11,8), %xmm4

	vmovsd	(%rsi,%r11,8), %xmm5
	vmulsd	%xmm4, %xmm5, %xmm5
	vaddsd	%xmm5, %xmm2, %xmm2

	vmovsd	(%rdx,%r11,8), %xmm5
	vmulsd	%xmm4, %xmm5, %xmm5
	vaddsd	%xmm5, %xmm3, %xmm3

	incq	%r11
	jmp	.Lscalar_loop

.Lstore:
	vmovsd	%xmm2, (%rcx,%r10,8)

	vmulsd	%xmm0, %xmm2, %xmm4
	vmulsd	%xmm1, %xmm3, %xmm5
	vaddsd	%xmm5, %xmm4, %xmm4
	vmovsd	%xmm4, (%r9,%r10,8)

	leaq	(%rsi,%rdi,8), %rsi
	leaq	(%rdx,%rdi,8), %rdx
	incq	%r10
	cmpq	%rdi, %r10
	jl	.Lrow_loop

	vzeroupper
	ret
	.size	gesummv, .-gesummv

	.section	.note.GNU-stack,"",@progbits
