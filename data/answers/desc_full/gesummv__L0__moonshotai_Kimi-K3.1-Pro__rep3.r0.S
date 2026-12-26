	.text
	.globl	gesummv
	.type	gesummv, @function
gesummv:
	# rdi = n, xmm0 = alpha, xmm1 = beta
	# rsi = A, rdx = B, rcx = tmp, r8 = x, r9 = y

	movq	%rdi, %r10
	andq	$-4, %r10		# largest multiple of 4 not exceeding n
	movq	%rdi, %r11		# number of rows remaining

	.p2align 4
.Lrow_loop:
	vxorpd	%ymm2, %ymm2, %ymm2	# vector partial sums for tmp[i]
	vxorpd	%ymm3, %ymm3, %ymm3	# vector partial sums for y[i]
	xorl	%eax, %eax		# j = 0

	cmpq	%r10, %rax
	jge	.Lreduce

	.p2align 4
.Lvector_loop:
	vmovupd	(%r8,%rax,8), %ymm4
	vmulpd	(%rsi,%rax,8), %ymm4, %ymm5
	vaddpd	%ymm5, %ymm2, %ymm2
	vmulpd	(%rdx,%rax,8), %ymm4, %ymm4
	vaddpd	%ymm4, %ymm3, %ymm3

	addq	$4, %rax
	cmpq	%r10, %rax
	jl	.Lvector_loop

.Lreduce:
	# Reduce each set of four vector partial sums to one scalar.
	vextractf128	$1, %ymm2, %xmm4
	vaddpd	%xmm4, %xmm2, %xmm2
	vunpckhpd	%xmm2, %xmm2, %xmm4
	vaddsd	%xmm4, %xmm2, %xmm2

	vextractf128	$1, %ymm3, %xmm5
	vaddpd	%xmm5, %xmm3, %xmm3
	vunpckhpd	%xmm3, %xmm3, %xmm5
	vaddsd	%xmm5, %xmm3, %xmm3

	# Handle the remaining zero to three columns.
	cmpq	%rdi, %rax
	jge	.Lfinish_row

	.p2align 4
.Lscalar_tail:
	vmovsd	(%r8,%rax,8), %xmm4
	vmulsd	(%rsi,%rax,8), %xmm4, %xmm5
	vaddsd	%xmm5, %xmm2, %xmm2
	vmulsd	(%rdx,%rax,8), %xmm4, %xmm4
	vaddsd	%xmm4, %xmm3, %xmm3

	incq	%rax
	cmpq	%rdi, %rax
	jl	.Lscalar_tail

.Lfinish_row:
	vmovsd	%xmm2, (%rcx)		# tmp[i]
	vmulsd	%xmm0, %xmm2, %xmm2	# alpha * tmp[i]
	vmulsd	%xmm1, %xmm3, %xmm3	# beta * y[i]
	vaddsd	%xmm3, %xmm2, %xmm2
	vmovsd	%xmm2, (%r9)

	# Advance to the next matrix row and next output element.
	leaq	(%rsi,%rdi,8), %rsi
	leaq	(%rdx,%rdi,8), %rdx
	addq	$8, %rcx
	addq	$8, %r9

	decq	%r11
	jnz	.Lrow_loop

	vzeroupper
	ret
	.size	gesummv, .-gesummv

	.section	.note.GNU-stack,"",@progbits
