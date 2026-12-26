	.text
	.globl	gesummv
	.type	gesummv, @function
gesummv:
	pushq	%rbx

	# RBX = n rounded down to a multiple of four.
	movq	%rdi, %rbx
	andq	$-4, %rbx

	# R11 = matrix row stride in bytes; R10 = row index.
	leaq	0(,%rdi,8), %r11
	xorl	%r10d, %r10d

.Lrow_loop:
	vxorpd	%ymm2, %ymm2, %ymm2	# A dot-product accumulator
	vxorpd	%ymm3, %ymm3, %ymm3	# B dot-product accumulator
	xorl	%eax, %eax			# column index j

	cmpq	%rbx, %rax
	jae	.Lreduce

.Lvector_loop:
	vmovupd	(%r8,%rax,8), %ymm6
	vmovupd	(%rsi,%rax,8), %ymm4
	vmovupd	(%rdx,%rax,8), %ymm5

	vmulpd	%ymm6, %ymm4, %ymm4
	vmulpd	%ymm6, %ymm5, %ymm5
	vaddpd	%ymm4, %ymm2, %ymm2
	vaddpd	%ymm5, %ymm3, %ymm3

	addq	$4, %rax
	cmpq	%rbx, %rax
	jb	.Lvector_loop

.Lreduce:
	# Reduce the four A lanes to the low double of XMM2.
	vextractf128	$1, %ymm2, %xmm4
	vaddpd	%xmm4, %xmm2, %xmm2
	vunpckhpd	%xmm2, %xmm2, %xmm4
	vaddsd	%xmm4, %xmm2, %xmm2

	# Reduce the four B lanes to the low double of XMM3.
	vextractf128	$1, %ymm3, %xmm5
	vaddpd	%xmm5, %xmm3, %xmm3
	vunpckhpd	%xmm3, %xmm3, %xmm5
	vaddsd	%xmm5, %xmm3, %xmm3

	cmpq	%rdi, %rax
	jae	.Lstore_row

.Lscalar_loop:
	vmovsd	(%r8,%rax,8), %xmm6

	vmovsd	(%rsi,%rax,8), %xmm4
	vmulsd	%xmm6, %xmm4, %xmm4
	vaddsd	%xmm4, %xmm2, %xmm2

	vmovsd	(%rdx,%rax,8), %xmm5
	vmulsd	%xmm6, %xmm5, %xmm5
	vaddsd	%xmm5, %xmm3, %xmm3

	incq	%rax
	cmpq	%rdi, %rax
	jb	.Lscalar_loop

.Lstore_row:
	vmovsd	%xmm2, (%rcx,%r10,8)

	vmulsd	%xmm0, %xmm2, %xmm4	# alpha * tmp[i]
	vmulsd	%xmm1, %xmm3, %xmm5	# beta * B row sum
	vaddsd	%xmm5, %xmm4, %xmm4
	vmovsd	%xmm4, (%r9,%r10,8)

	addq	%r11, %rsi
	addq	%r11, %rdx
	incq	%r10
	cmpq	%rdi, %r10
	jb	.Lrow_loop

	vzeroupper
	popq	%rbx
	ret
	.size	gesummv, .-gesummv

	.section	.note.GNU-stack,"",@progbits
