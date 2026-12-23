	.text
	.globl	gesummv
	.type	gesummv, @function
gesummv:
	pushq	%rbx

	# Row stride in bytes and the vectorized inner-loop endpoint.
	leaq	0(,%rdi,8), %r10
	movq	%rdi, %r11
	andq	$-4, %r11

	xorl	%ebx, %ebx              # i = 0

.Lgesummv_row:
	vxorpd	%ymm2, %ymm2, %ymm2     # A-row accumulator
	vxorpd	%ymm3, %ymm3, %ymm3     # B-row accumulator
	xorl	%eax, %eax              # j = 0

.Lgesummv_vector_loop:
	cmpq	%r11, %rax
	jae	.Lgesummv_reduce

	vmovupd	(%r8,%rax,8), %ymm4     # x[j..j+3]
	vmovupd	(%rsi,%rax,8), %ymm5    # A[i,j..j+3]
	vmulpd	%ymm4, %ymm5, %ymm5
	vaddpd	%ymm5, %ymm2, %ymm2

	vmovupd	(%rdx,%rax,8), %ymm6    # B[i,j..j+3]
	vmulpd	%ymm4, %ymm6, %ymm6
	vaddpd	%ymm6, %ymm3, %ymm3

	addq	$4, %rax
	jmp	.Lgesummv_vector_loop

.Lgesummv_reduce:
	# Reduce each four-lane accumulator to its low scalar lane.
	vextractf128	$1, %ymm2, %xmm4
	vaddpd	%xmm4, %xmm2, %xmm2
	vpermilpd	$1, %xmm2, %xmm4
	vaddsd	%xmm4, %xmm2, %xmm2

	vextractf128	$1, %ymm3, %xmm5
	vaddpd	%xmm5, %xmm3, %xmm3
	vpermilpd	$1, %xmm3, %xmm5
	vaddsd	%xmm5, %xmm3, %xmm3

	movq	%r11, %rax              # j = n & ~3

.Lgesummv_scalar_loop:
	cmpq	%rdi, %rax
	jae	.Lgesummv_row_finish

	vmovsd	(%r8,%rax,8), %xmm4     # x[j]

	vmovsd	(%rsi,%rax,8), %xmm5    # A[i,j]
	vmulsd	%xmm4, %xmm5, %xmm5
	vaddsd	%xmm5, %xmm2, %xmm2

	vmovsd	(%rdx,%rax,8), %xmm6    # B[i,j]
	vmulsd	%xmm4, %xmm6, %xmm6
	vaddsd	%xmm6, %xmm3, %xmm3

	incq	%rax
	jmp	.Lgesummv_scalar_loop

.Lgesummv_row_finish:
	vmovsd	%xmm2, (%rcx,%rbx,8)    # tmp[i]

	vmulsd	%xmm0, %xmm2, %xmm4     # alpha * tmp[i]
	vmulsd	%xmm1, %xmm3, %xmm5     # beta * B-row dot product
	vaddsd	%xmm5, %xmm4, %xmm4
	vmovsd	%xmm4, (%r9,%rbx,8)     # y[i]

	addq	%r10, %rsi              # Next A row
	addq	%r10, %rdx              # Next B row
	incq	%rbx
	cmpq	%rdi, %rbx
	jl	.Lgesummv_row

	vzeroupper
	popq	%rbx
	ret
	.size	gesummv, .-gesummv

	.section	.note.GNU-stack,"",@progbits
