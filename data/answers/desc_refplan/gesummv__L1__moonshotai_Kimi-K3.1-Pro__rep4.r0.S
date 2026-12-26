	.text
	.globl	gesummv
	.type	gesummv, @function
gesummv:
	# rax = n rounded down to a multiple of four.
	movq	%rdi, %rax
	andq	$-4, %rax

	# r10 = row index i.
	xorl	%r10d, %r10d

.Lrow_loop:
	cmpq	%rdi, %r10
	jge	.Ldone

	# Accumulators for the A and B row products.
	vxorpd	%ymm2, %ymm2, %ymm2
	vxorpd	%ymm3, %ymm3, %ymm3

	# r11 = column index j.
	xorl	%r11d, %r11d

.Lvector_test:
	cmpq	%rax, %r11
	jge	.Lreduce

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
	# Reduce each four-lane accumulator to its low scalar lane.
	vextractf128	$1, %ymm2, %xmm4
	vaddpd	%xmm4, %xmm2, %xmm2
	vpermilpd	$1, %xmm2, %xmm4
	vaddsd	%xmm4, %xmm2, %xmm2

	vextractf128	$1, %ymm3, %xmm4
	vaddpd	%xmm4, %xmm3, %xmm3
	vpermilpd	$1, %xmm3, %xmm4
	vaddsd	%xmm4, %xmm3, %xmm3

.Lscalar_test:
	cmpq	%rdi, %r11
	jge	.Lstore

	vmovsd	(%r8,%r11,8), %xmm4

	vmulsd	(%rsi,%r11,8), %xmm4, %xmm5
	vaddsd	%xmm5, %xmm2, %xmm2

	vmulsd	(%rdx,%r11,8), %xmm4, %xmm5
	vaddsd	%xmm5, %xmm3, %xmm3

	incq	%r11
	jmp	.Lscalar_test

.Lstore:
	# tmp[i] = sum(A[i][j] * x[j]).
	vmovsd	%xmm2, (%rcx,%r10,8)

	# y[i] = alpha * tmp_sum + beta * B_sum.
	vmulsd	%xmm0, %xmm2, %xmm4
	vmulsd	%xmm1, %xmm3, %xmm5
	vaddsd	%xmm5, %xmm4, %xmm4
	vmovsd	%xmm4, (%r9,%r10,8)

	# Advance both matrix pointers by one row (8*n bytes).
	leaq	(%rsi,%rdi,8), %rsi
	leaq	(%rdx,%rdi,8), %rdx

	incq	%r10
	jmp	.Lrow_loop

.Ldone:
	vzeroupper
	ret
	.size	gesummv, .-gesummv

	.section	.note.GNU-stack,"",@progbits
