	.text
	.globl	gesummv
	.type	gesummv, @function
gesummv:
	# rax = number of columns handled by the vector loop.
	movq	%rdi, %rax
	andq	$-4, %rax

	# rcx = matrix row stride in bytes; tmp is not needed.
	movq	%rdi, %rcx
	shlq	$3, %rcx

	xorl	%r10d, %r10d		# i = 0

.Lrow_loop:
	vxorpd	%ymm2, %ymm2, %ymm2	# A-row accumulator
	vxorpd	%ymm3, %ymm3, %ymm3	# B-row accumulator
	xorl	%r11d, %r11d		# j = 0

.Lvector_test:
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
	jmp	.Lvector_test

.Lreduce:
	# Reduce the four A-product lanes to xmm2[63:0].
	vextractf128	$1, %ymm2, %xmm4
	vaddpd	%xmm4, %xmm2, %xmm2
	vpermilpd	$1, %xmm2, %xmm4
	vaddsd	%xmm4, %xmm2, %xmm2

	# Reduce the four B-product lanes to xmm3[63:0].
	vextractf128	$1, %ymm3, %xmm4
	vaddpd	%xmm4, %xmm3, %xmm3
	vpermilpd	$1, %xmm3, %xmm4
	vaddsd	%xmm4, %xmm3, %xmm3

.Ltail_test:
	cmpq	%rdi, %r11
	jae	.Lstore

	vmovsd	(%r8,%r11,8), %xmm4

	vmovsd	(%rsi,%r11,8), %xmm5
	vmulsd	%xmm4, %xmm5, %xmm5
	vaddsd	%xmm5, %xmm2, %xmm2

	vmovsd	(%rdx,%r11,8), %xmm5
	vmulsd	%xmm4, %xmm5, %xmm5
	vaddsd	%xmm5, %xmm3, %xmm3

	incq	%r11
	jmp	.Ltail_test

.Lstore:
	vmulsd	%xmm0, %xmm2, %xmm2	# alpha * (A row dot x)
	vmulsd	%xmm1, %xmm3, %xmm3	# beta  * (B row dot x)
	vaddsd	%xmm3, %xmm2, %xmm2
	vmovsd	%xmm2, (%r9,%r10,8)

	addq	%rcx, %rsi		# Advance to the next A row.
	addq	%rcx, %rdx		# Advance to the next B row.
	incq	%r10
	cmpq	%rdi, %r10
	jb	.Lrow_loop

	vzeroupper
	ret
	.size	gesummv, .-gesummv

	.section	.note.GNU-stack,"",@progbits
