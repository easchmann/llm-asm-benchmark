	.text
	.globl	gesummv
	.type	gesummv, @function
	.p2align 4
gesummv:
	# rdi = n, rsi = A, rdx = B, rcx = tmp, r8 = x, r9 = y
	# xmm0 = alpha, xmm1 = beta
	movq	%rdi, %rax
	andq	$-4, %rax		# rax = n rounded down to a multiple of 4
	xorl	%r10d, %r10d		# r10 = i

.Lrow_loop:
	vxorpd	%ymm2, %ymm2, %ymm2	# A-row accumulator
	vxorpd	%ymm3, %ymm3, %ymm3	# B-row accumulator
	xorl	%r11d, %r11d		# r11 = j

.Lvector_test:
	cmpq	%rax, %r11
	jge	.Lvector_done

	vmovupd	(%r8,%r11,8), %ymm4
	vmovupd	(%rsi,%r11,8), %ymm5
	vmulpd	%ymm5, %ymm4, %ymm5
	vaddpd	%ymm5, %ymm2, %ymm2

	vmovupd	(%rdx,%r11,8), %ymm5
	vmulpd	%ymm5, %ymm4, %ymm5
	vaddpd	%ymm5, %ymm3, %ymm3

	addq	$4, %r11
	jmp	.Lvector_test

.Lvector_done:
	# Reduce the four lanes of each accumulator to a scalar.
	vextractf128	$1, %ymm2, %xmm4
	vaddpd	%xmm4, %xmm2, %xmm2
	vunpckhpd	%xmm2, %xmm2, %xmm4
	vaddsd	%xmm4, %xmm2, %xmm2

	vextractf128	$1, %ymm3, %xmm5
	vaddpd	%xmm5, %xmm3, %xmm3
	vunpckhpd	%xmm3, %xmm3, %xmm5
	vaddsd	%xmm5, %xmm3, %xmm3

.Lscalar_test:
	cmpq	%rdi, %r11
	jge	.Lstore_row

	vmovsd	(%r8,%r11,8), %xmm5

	vmovsd	(%rsi,%r11,8), %xmm4
	vmulsd	%xmm5, %xmm4, %xmm4
	vaddsd	%xmm4, %xmm2, %xmm2

	vmovsd	(%rdx,%r11,8), %xmm4
	vmulsd	%xmm5, %xmm4, %xmm4
	vaddsd	%xmm4, %xmm3, %xmm3

	incq	%r11
	jmp	.Lscalar_test

.Lstore_row:
	vmovsd	%xmm2, (%rcx,%r10,8)

	vmulsd	%xmm2, %xmm0, %xmm4	# alpha * (A row dot x)
	vmulsd	%xmm3, %xmm1, %xmm5	# beta  * (B row dot x)
	vaddsd	%xmm5, %xmm4, %xmm4
	vmovsd	%xmm4, (%r9,%r10,8)

	leaq	(%rsi,%rdi,8), %rsi	# Advance to the next row of A.
	leaq	(%rdx,%rdi,8), %rdx	# Advance to the next row of B.
	incq	%r10
	cmpq	%rdi, %r10
	jl	.Lrow_loop

	vzeroupper
	ret
	.size	gesummv, .-gesummv

	.section	.note.GNU-stack,"",@progbits
