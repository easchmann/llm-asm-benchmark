	.text
	.globl	gesummv
	.type	gesummv, @function
gesummv:
	# Arguments:
	#   rdi   = n
	#   xmm0  = alpha
	#   xmm1  = beta
	#   rsi   = A
	#   rdx   = B
	#   rcx   = tmp (unused)
	#   r8    = x
	#   r9    = y

	movq	%rdi, %r10
	salq	$3, %r10		# row stride in bytes

	movq	%rdi, %r11
	andq	$-4, %r11		# number of elements handled by AVX loop

	movq	%rdi, %rax		# rows remaining

.Lrow_loop:
	vxorpd	%ymm2, %ymm2, %ymm2	# partial sums for A
	vxorpd	%ymm3, %ymm3, %ymm3	# partial sums for B
	xorl	%ecx, %ecx		# j = 0

	cmpq	%r11, %rcx
	jae	.Lreduce

.Lvector_loop:
	vmovupd	(%r8,%rcx,8), %ymm4

	vmovupd	(%rsi,%rcx,8), %ymm5
	vmulpd	%ymm5, %ymm4, %ymm5
	vaddpd	%ymm5, %ymm2, %ymm2

	vmovupd	(%rdx,%rcx,8), %ymm5
	vmulpd	%ymm5, %ymm4, %ymm5
	vaddpd	%ymm5, %ymm3, %ymm3

	addq	$4, %rcx
	cmpq	%r11, %rcx
	jb	.Lvector_loop

.Lreduce:
	# Reduce the four lanes of each vector accumulator.
	vextractf128	$1, %ymm2, %xmm4
	vaddpd	%xmm4, %xmm2, %xmm2
	vunpckhpd	%xmm2, %xmm2, %xmm4
	vaddsd	%xmm4, %xmm2, %xmm2

	vextractf128	$1, %ymm3, %xmm5
	vaddpd	%xmm5, %xmm3, %xmm3
	vunpckhpd	%xmm3, %xmm3, %xmm5
	vaddsd	%xmm5, %xmm3, %xmm3

	cmpq	%rdi, %rcx
	jae	.Lstore

.Lscalar_loop:
	vmovsd	(%r8,%rcx,8), %xmm4

	vmulsd	(%rsi,%rcx,8), %xmm4, %xmm5
	vaddsd	%xmm5, %xmm2, %xmm2

	vmulsd	(%rdx,%rcx,8), %xmm4, %xmm5
	vaddsd	%xmm5, %xmm3, %xmm3

	incq	%rcx
	cmpq	%rdi, %rcx
	jb	.Lscalar_loop

.Lstore:
	vmulsd	%xmm0, %xmm2, %xmm2	# alpha * dot(A_row, x)
	vmulsd	%xmm1, %xmm3, %xmm3	# beta  * dot(B_row, x)
	vaddsd	%xmm3, %xmm2, %xmm2
	vmovsd	%xmm2, (%r9)

	addq	%r10, %rsi		# next row of A
	addq	%r10, %rdx		# next row of B
	addq	$8, %r9			# next element of y

	decq	%rax
	jne	.Lrow_loop

	vzeroupper
	ret
	.size	gesummv, .-gesummv

	.section	.note.GNU-stack,"",@progbits
