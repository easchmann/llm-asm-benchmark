	.text
	.globl	gesummv
	.type	gesummv, @function
gesummv:
	# R11 = row stride in bytes (8*n), RCX = n rounded down to a multiple of 4.
	movq	%rdi, %r11
	shlq	$3, %r11
	movq	%rdi, %rcx
	andq	$-4, %rcx

	# R10 = row index i; RSI and RDX point to the current rows of A and B.
	xorl	%r10d, %r10d

.Lrow_loop:
	vxorpd	%ymm2, %ymm2, %ymm2
	vxorpd	%ymm3, %ymm3, %ymm3
	xorl	%eax, %eax

.Lvector_loop:
	cmpq	%rcx, %rax
	jae	.Lreduce

	vmovupd	(%r8,%rax,8), %ymm4

	vmovupd	(%rsi,%rax,8), %ymm5
	vmulpd	%ymm4, %ymm5, %ymm5
	vaddpd	%ymm5, %ymm2, %ymm2

	vmovupd	(%rdx,%rax,8), %ymm5
	vmulpd	%ymm4, %ymm5, %ymm5
	vaddpd	%ymm5, %ymm3, %ymm3

	addq	$4, %rax
	jmp	.Lvector_loop

.Lreduce:
	# Reduce the four lanes of each vector accumulator to a scalar sum.
	vextractf128	$1, %ymm2, %xmm4
	vaddpd	%xmm4, %xmm2, %xmm2
	vunpckhpd	%xmm2, %xmm2, %xmm4
	vaddsd	%xmm4, %xmm2, %xmm2

	vextractf128	$1, %ymm3, %xmm4
	vaddpd	%xmm4, %xmm3, %xmm3
	vunpckhpd	%xmm3, %xmm3, %xmm4
	vaddsd	%xmm4, %xmm3, %xmm3

.Lscalar_loop:
	cmpq	%rdi, %rax
	jae	.Lstore_row

	vmovsd	(%r8,%rax,8), %xmm4

	vmovsd	(%rsi,%rax,8), %xmm5
	vmulsd	%xmm4, %xmm5, %xmm5
	vaddsd	%xmm5, %xmm2, %xmm2

	vmovsd	(%rdx,%rax,8), %xmm5
	vmulsd	%xmm4, %xmm5, %xmm5
	vaddsd	%xmm5, %xmm3, %xmm3

	incq	%rax
	jmp	.Lscalar_loop

.Lstore_row:
	# y[i] = alpha * sumA + beta * sumB.
	vmulsd	%xmm0, %xmm2, %xmm2
	vmulsd	%xmm1, %xmm3, %xmm3
	vaddsd	%xmm3, %xmm2, %xmm2
	vmovsd	%xmm2, (%r9,%r10,8)

	addq	%r11, %rsi
	addq	%r11, %rdx
	incq	%r10
	cmpq	%rdi, %r10
	jb	.Lrow_loop

	vzeroupper
	ret
	.size	gesummv, .-gesummv

	.section	.note.GNU-stack,"",@progbits
