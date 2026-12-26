	.text
	.globl	gesummv
	.type	gesummv, @function
	.p2align	4
gesummv:
	pushq	%rbx

	# rdi = n, rsi = A, rdx = B, r8 = x, r9 = y
	# xmm0 = alpha, xmm1 = beta
	# tmp is not needed.
	movq	%rdi, %r10		# Number of rows remaining
	movq	%rdi, %r11
	shlq	$3, %r11		# Matrix row stride in bytes
	movq	%rdi, %rbx
	andq	$-4, %rbx		# End of the four-element vector portion

.Lrow_loop:
	vxorpd	%ymm2, %ymm2, %ymm2	# Four partial sums for A*x
	vxorpd	%ymm3, %ymm3, %ymm3	# Four partial sums for B*x
	xorl	%eax, %eax		# Column index

.Lvector_loop:
	cmpq	%rbx, %rax
	jae	.Lreduce

	vmovupd	(%r8,%rax,8), %ymm4	# x[j:j+4]

	vmovupd	(%rsi,%rax,8), %ymm5
	vmulpd	%ymm5, %ymm4, %ymm5
	vaddpd	%ymm5, %ymm2, %ymm2

	vmovupd	(%rdx,%rax,8), %ymm5
	vmulpd	%ymm5, %ymm4, %ymm5
	vaddpd	%ymm5, %ymm3, %ymm3

	addq	$4, %rax
	jmp	.Lvector_loop

.Lreduce:
	# Reduce each set of four partial sums to one scalar.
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
	jae	.Lstore

	vmovsd	(%r8,%rax,8), %xmm4

	vmulsd	(%rsi,%rax,8), %xmm4, %xmm5
	vaddsd	%xmm5, %xmm2, %xmm2

	vmulsd	(%rdx,%rax,8), %xmm4, %xmm5
	vaddsd	%xmm5, %xmm3, %xmm3

	incq	%rax
	jmp	.Lscalar_loop

.Lstore:
	vmulsd	%xmm0, %xmm2, %xmm2	# alpha * (A*x)[i]
	vmulsd	%xmm1, %xmm3, %xmm3	# beta  * (B*x)[i]
	vaddsd	%xmm3, %xmm2, %xmm2
	vmovsd	%xmm2, (%r9)

	addq	$8, %r9
	addq	%r11, %rsi		# Advance to the next row of A
	addq	%r11, %rdx		# Advance to the next row of B
	decq	%r10
	jne	.Lrow_loop

	vzeroupper
	popq	%rbx
	ret
	.size	gesummv, .-gesummv

	.section	.note.GNU-stack,"",@progbits
