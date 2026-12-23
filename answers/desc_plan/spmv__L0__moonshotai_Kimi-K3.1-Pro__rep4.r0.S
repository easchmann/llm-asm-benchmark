	.text
	.globl spmv
	.type spmv, @function
spmv:
	# Load the seventh argument before changing the stack pointer.
	movq	8(%rsp), %r10		# y
	pushq	%rbx
	xorl	%r11d, %r11d		# i = 0

.Lrow_loop:
	movq	(%rdx,%r11,8), %rax	# k = rowptr[i]
	movq	8(%rdx,%r11,8), %rbx	# end = rowptr[i+1]
	vxorpd	%ymm0, %ymm0, %ymm0	# vector accumulator = 0

.Lvector_test:
	movq	%rbx, %rsi
	subq	%rax, %rsi		# end - k
	cmpq	$4, %rsi
	jl	.Lreduce

	vmovdqu	(%rcx,%rax,8), %ymm1	# four 64-bit column indices
	vmovupd	(%r8,%rax,8), %ymm4	# four matrix values
	vpcmpeqd	%ymm3, %ymm3, %ymm3	# all-ones gather mask
	vgatherqpd	%ymm3, (%r9,%ymm1,8), %ymm2
	vmulpd	%ymm4, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0

	addq	$4, %rax
	jmp	.Lvector_test

.Lreduce:
	vextractf128	$1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0
	vpermilpd	$1, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0

.Lscalar_test:
	cmpq	%rbx, %rax
	jge	.Lstore_row

	movq	(%rcx,%rax,8), %rsi	# col[k]
	vmovsd	(%r8,%rax,8), %xmm2	# val[k]
	vmovsd	(%r9,%rsi,8), %xmm3	# x[col[k]]
	vmulsd	%xmm3, %xmm2, %xmm2
	vaddsd	%xmm2, %xmm0, %xmm0

	incq	%rax
	jmp	.Lscalar_test

.Lstore_row:
	vmovsd	%xmm0, (%r10,%r11,8)	# y[i] = sum
	incq	%r11
	cmpq	%rdi, %r11
	jl	.Lrow_loop

	vzeroupper
	popq	%rbx
	ret
	.size spmv, .-spmv

	.section .note.GNU-stack,"",@progbits
