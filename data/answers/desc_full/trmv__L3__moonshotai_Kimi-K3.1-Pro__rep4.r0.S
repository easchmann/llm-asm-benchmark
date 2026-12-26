	.text
	.globl trmv
	.type trmv, @function
trmv:
	# rdi = n, rsi = current row of L, rdx = x, rcx = y
	movq	%rdi, %r9
	salq	$3, %r9			# r9 = row stride in bytes
	xorl	%r8d, %r8d		# r8 = i

.Ltrmv_row:
	leaq	1(%r8), %r10		# r10 = row length = i + 1
	xorl	%r11d, %r11d		# r11 = j
	vxorpd	%ymm0, %ymm0, %ymm0	# vector accumulator

	# Rows shorter than four elements go directly to the scalar loop.
	cmpq	$4, %r10
	jb	.Ltrmv_tail

	# Process eight elements per iteration with two accumulators.
	vxorpd	%ymm1, %ymm1, %ymm1
	movq	%r10, %rax
	andq	$-8, %rax		# end of the eight-element portion
	testq	%rax, %rax
	je	.Ltrmv_after_vec8

.Ltrmv_vec8:
	vmovupd	(%rsi,%r11,8), %ymm2
	vmulpd	(%rdx,%r11,8), %ymm2, %ymm2
	vmovupd	32(%rsi,%r11,8), %ymm3
	vmulpd	32(%rdx,%r11,8), %ymm3, %ymm3
	vaddpd	%ymm2, %ymm0, %ymm0
	vaddpd	%ymm3, %ymm1, %ymm1
	addq	$8, %r11
	cmpq	%rax, %r11
	jb	.Ltrmv_vec8

.Ltrmv_after_vec8:
	vaddpd	%ymm1, %ymm0, %ymm0

	# At most one additional full four-element vector remains.
	leaq	4(%r11), %rax
	cmpq	%r10, %rax
	ja	.Ltrmv_reduce
	vmovupd	(%rsi,%r11,8), %ymm2
	vmulpd	(%rdx,%r11,8), %ymm2, %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0
	addq	$4, %r11

.Ltrmv_reduce:
	# Horizontal sum of the four double-precision lanes.
	vextractf128	$1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0
	vunpckhpd	%xmm0, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0

.Ltrmv_tail:
	# Handle zero to three remaining elements, or an entire short row.
	cmpq	%r10, %r11
	jae	.Ltrmv_store
	vmovsd	(%rsi,%r11,8), %xmm2
	vmulsd	(%rdx,%r11,8), %xmm2, %xmm2
	vaddsd	%xmm2, %xmm0, %xmm0
	incq	%r11
	jmp	.Ltrmv_tail

.Ltrmv_store:
	vmovsd	%xmm0, (%rcx,%r8,8)
	addq	%r9, %rsi		# advance to the next matrix row
	incq	%r8
	cmpq	%rdi, %r8
	jb	.Ltrmv_row

	vzeroupper
	ret
	.size trmv, .-trmv

	.section .note.GNU-stack,"",@progbits
