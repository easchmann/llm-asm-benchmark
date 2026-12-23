	.text
	.globl	spmv
	.type	spmv, @function
spmv:
	/* The seventh argument, y, is above the return address. */
	movq	8(%rsp), %r10

.Lrow_loop:
	/* RAX = first nonzero of this row, R11 = end position. */
	movq	(%rdx), %rax
	movq	8(%rdx), %r11

	vxorpd	%ymm0, %ymm0, %ymm0

	/* RSI = number of entries not yet handled by the vector loop. */
	movq	%r11, %rsi
	subq	%rax, %rsi

	cmpq	$4, %rsi
	jb	.Lreduce

.Lvector_loop:
	/* Load four full 64-bit column indices. */
	vmovdqu	(%rcx,%rax,8), %ymm1

	/* Recreate the mask because VGATHERQPD consumes it. */
	vpcmpeqd	%ymm2, %ymm2, %ymm2

	/* Gather x[col[j]], ..., x[col[j+3]]. */
	vgatherqpd	%ymm2, (%r9,%ymm1,8), %ymm3

	/* Accumulate four val[j] * x[col[j]] products. */
	vmovupd	(%r8,%rax,8), %ymm4
	vmulpd	%ymm3, %ymm4, %ymm4
	vaddpd	%ymm4, %ymm0, %ymm0

	addq	$4, %rax
	subq	$4, %rsi
	cmpq	$4, %rsi
	jae	.Lvector_loop

.Lreduce:
	/* Reduce the four accumulator lanes to XMM0's low double. */
	vextractf128	$1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0
	vunpckhpd	%xmm0, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0

	/* Handle the remaining zero to three entries. */
	cmpq	%r11, %rax
	jae	.Lstore_row

.Lscalar_loop:
	movq	(%rcx,%rax,8), %rsi
	vmovsd	(%r8,%rax,8), %xmm4
	vmulsd	(%r9,%rsi,8), %xmm4, %xmm4
	vaddsd	%xmm4, %xmm0, %xmm0

	incq	%rax
	cmpq	%r11, %rax
	jb	.Lscalar_loop

.Lstore_row:
	vmovsd	%xmm0, (%r10)

	addq	$8, %rdx
	addq	$8, %r10
	decq	%rdi
	jnz	.Lrow_loop

	vzeroupper
	ret

	.size	spmv, .-spmv
	.section	.note.GNU-stack,"",@progbits
