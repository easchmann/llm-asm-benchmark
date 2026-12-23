	.text
	.globl	atax
	.type	atax, @function
atax:
	# r10 = n rounded down to a multiple of four.
	movq	%rsi, %r10
	andq	$-4, %r10

	# Zero all n elements of y.
	vxorpd	%ymm0, %ymm0, %ymm0
	xorl	%eax, %eax
.Lzero_vector:
	cmpq	%r10, %rax
	jae	.Lzero_tail
	vmovups	%ymm0, (%r8,%rax,8)
	addq	$4, %rax
	jmp	.Lzero_vector
.Lzero_tail:
	cmpq	%rsi, %rax
	jae	.Lzero_done
	vmovsd	%xmm0, (%r8,%rax,8)
	incq	%rax
	jmp	.Lzero_tail

.Lzero_done:
	# Each iteration handles one row. rdx points to that row, r9 to tmp[i],
	# and rdi is the number of rows remaining.
.Lrow:
	vxorpd	%ymm1, %ymm1, %ymm1
	xorl	%eax, %eax

	# Accumulate four independent dot-product lanes.
.Ldot_vector:
	cmpq	%r10, %rax
	jae	.Ldot_reduce
	vmovupd	(%rdx,%rax,8), %ymm2
	vmulpd	(%rcx,%rax,8), %ymm2, %ymm2
	vaddpd	%ymm2, %ymm1, %ymm1
	addq	$4, %rax
	jmp	.Ldot_vector

.Ldot_reduce:
	# Reduce the four lanes to a scalar in xmm1.
	vextractf128	$1, %ymm1, %xmm2
	vaddpd	%xmm2, %xmm1, %xmm1
	vunpckhpd	%xmm1, %xmm1, %xmm2
	vaddsd	%xmm2, %xmm1, %xmm1

.Ldot_tail:
	cmpq	%rsi, %rax
	jae	.Ldot_done
	vmovsd	(%rdx,%rax,8), %xmm2
	vmulsd	(%rcx,%rax,8), %xmm2, %xmm2
	vaddsd	%xmm2, %xmm1, %xmm1
	incq	%rax
	jmp	.Ldot_tail

.Ldot_done:
	# Save tmp[i] and broadcast it for the y update.
	vmovsd	%xmm1, (%r9)
	vbroadcastsd	(%r9), %ymm1
	xorl	%eax, %eax

.Lupdate_vector:
	cmpq	%r10, %rax
	jae	.Lupdate_tail
	vmovupd	(%rdx,%rax,8), %ymm2
	vmulpd	%ymm1, %ymm2, %ymm2
	vaddpd	(%r8,%rax,8), %ymm2, %ymm2
	vmovupd	%ymm2, (%r8,%rax,8)
	addq	$4, %rax
	jmp	.Lupdate_vector

.Lupdate_tail:
	cmpq	%rsi, %rax
	jae	.Lnext_row
	vmovsd	(%rdx,%rax,8), %xmm2
	vmulsd	%xmm1, %xmm2, %xmm2
	vaddsd	(%r8,%rax,8), %xmm2, %xmm2
	vmovsd	%xmm2, (%r8,%rax,8)
	incq	%rax
	jmp	.Lupdate_tail

.Lnext_row:
	leaq	(%rdx,%rsi,8), %rdx
	addq	$8, %r9
	decq	%rdi
	jne	.Lrow

	vzeroupper
	ret
	.size	atax, .-atax
	.section	.note.GNU-stack,"",@progbits
