	.text
	.globl	spmv
	.type	spmv, @function
spmv:
	movq	8(%rsp), %r10		# y

.Lrow_loop:
	movq	0(%rdx), %r11		# k = rowptr[i]
	movq	8(%rdx), %rax		# row_end = rowptr[i+1]
	addq	$8, %rdx
	vxorpd	%ymm0, %ymm0, %ymm0	# vector partial sums

.Lvector_check:
	movq	%rax, %rsi
	subq	%r11, %rsi		# nonzeros remaining in this row
	cmpq	$4, %rsi
	jl	.Lreduce

	vmovdqu	(%rcx,%r11,8), %ymm1	# four 64-bit column indices
	vxorpd	%ymm2, %ymm2, %ymm2	# gather destination
	vpcmpeqd %ymm3, %ymm3, %ymm3	# all-ones gather mask
	vgatherqpd %ymm3, (%r9,%ymm1,8), %ymm2

	vmovupd	(%r8,%r11,8), %ymm1	# four matrix values
	vmulpd	%ymm1, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0

	addq	$4, %r11
	jmp	.Lvector_check

.Lreduce:
	vextractf128 $1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0
	vshufpd	$1, %xmm0, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0

.Lscalar_check:
	cmpq	%rax, %r11
	jge	.Lstore

	movq	(%rcx,%r11,8), %rsi	# scalar column index
	vmovsd	(%r8,%r11,8), %xmm1
	vmulsd	(%r9,%rsi,8), %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0

	incq	%r11
	jmp	.Lscalar_check

.Lstore:
	vmovsd	%xmm0, (%r10)
	addq	$8, %r10
	decq	%rdi
	jnz	.Lrow_loop

	vzeroupper
	ret
	.size	spmv, .-spmv

	.section	.note.GNU-stack,"",@progbits
