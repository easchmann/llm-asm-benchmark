	.text
	.globl	gesummv
	.type	gesummv, @function
gesummv:
	# rdi = n, rsi = A, rdx = B, rcx = tmp, r8 = x, r9 = y
	# xmm0 = alpha, xmm1 = beta
	movq	%rdi, %rax
	andq	$-4, %rax		# rax = n rounded down to a multiple of 4
	xorl	%r10d, %r10d		# r10 = i

	testq	%rdi, %rdi
	jle	.Ldone

.Lrow_loop:
	vxorpd	%ymm2, %ymm2, %ymm2	# A-row accumulator
	vxorpd	%ymm3, %ymm3, %ymm3	# B-row accumulator
	xorl	%r11d, %r11d		# r11 = j

.Lvector_loop:
	cmpq	%rax, %r11
	jge	.Lreduce

	vmovupd	(%r8,%r11,8), %ymm4
	vmulpd	(%rsi,%r11,8), %ymm4, %ymm5
	vaddpd	%ymm5, %ymm2, %ymm2
	vmulpd	(%rdx,%r11,8), %ymm4, %ymm5
	vaddpd	%ymm5, %ymm3, %ymm3

	addq	$4, %r11
	jmp	.Lvector_loop

.Lreduce:
	# Reduce the four lanes of each accumulator to its low scalar lane.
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
	jge	.Lrow_done

	vmovsd	(%r8,%r11,8), %xmm4
	vmulsd	(%rsi,%r11,8), %xmm4, %xmm4
	vaddsd	%xmm4, %xmm2, %xmm2

	vmovsd	(%r8,%r11,8), %xmm4
	vmulsd	(%rdx,%r11,8), %xmm4, %xmm4
	vaddsd	%xmm4, %xmm3, %xmm3

	incq	%r11
	jmp	.Lscalar_loop

.Lrow_done:
	vmovsd	%xmm2, (%rcx,%r10,8)	# tmp[i] = sum(A[i][:] * x)

	vmulsd	%xmm0, %xmm2, %xmm4	# alpha * A-sum
	vmulsd	%xmm1, %xmm3, %xmm5	# beta * B-sum
	vaddsd	%xmm5, %xmm4, %xmm4
	vmovsd	%xmm4, (%r9,%r10,8)

	leaq	(%rsi,%rdi,8), %rsi	# Advance to the next rows of A and B.
	leaq	(%rdx,%rdi,8), %rdx
	incq	%r10
	cmpq	%rdi, %r10
	jl	.Lrow_loop

.Ldone:
	vzeroupper
	ret
	.size	gesummv, .-gesummv

	.section	.note.GNU-stack,"",@progbits
