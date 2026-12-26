	.text
	.globl	gesummv
	.type	gesummv, @function
gesummv:
	# rax = largest multiple of 4 not exceeding n.
	movq	%rdi, %rax
	andq	$-4, %rax

	xorl	%r10d, %r10d		# i = 0

.Lrow_loop:
	cmpq	%rdi, %r10
	jge	.Ldone

	vxorpd	%ymm2, %ymm2, %ymm2	# A-row sum
	vxorpd	%ymm3, %ymm3, %ymm3	# B-row sum
	xorl	%r11d, %r11d		# j = 0

.Lvector_loop:
	cmpq	%rax, %r11
	jge	.Lreduce

	vmovupd	(%r8,%r11,8), %ymm4	# x[j..j+3]

	vmovupd	(%rsi,%r11,8), %ymm5
	vmulpd	%ymm4, %ymm5, %ymm5
	vaddpd	%ymm5, %ymm2, %ymm2

	vmovupd	(%rdx,%r11,8), %ymm5
	vmulpd	%ymm4, %ymm5, %ymm5
	vaddpd	%ymm5, %ymm3, %ymm3

	addq	$4, %r11
	jmp	.Lvector_loop

.Lreduce:
	# Add the upper 128 bits to the lower 128 bits of each sum.
	vextractf128	$1, %ymm2, %xmm4
	vaddpd	%xmm4, %xmm2, %xmm2
	vextractf128	$1, %ymm3, %xmm5
	vaddpd	%xmm5, %xmm3, %xmm3

	# Add the two remaining lanes; the result is in the low lane.
	vhaddpd	%xmm2, %xmm2, %xmm2
	vhaddpd	%xmm3, %xmm3, %xmm3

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
	vmovsd	%xmm2, (%rcx,%r10,8)	# tmp[i] = A-row sum

	vmulsd	%xmm0, %xmm2, %xmm4	# alpha * tmp[i]
	vmulsd	%xmm1, %xmm3, %xmm3	# beta * B-row sum
	vaddsd	%xmm3, %xmm4, %xmm4
	vmovsd	%xmm4, (%r9,%r10,8)

	# Advance both matrix pointers to the next row.
	leaq	(%rsi,%rdi,8), %rsi
	leaq	(%rdx,%rdi,8), %rdx

	incq	%r10
	jmp	.Lrow_loop

.Ldone:
	vzeroupper
	ret
	.size	gesummv, .-gesummv

	.section	.note.GNU-stack,"",@progbits
