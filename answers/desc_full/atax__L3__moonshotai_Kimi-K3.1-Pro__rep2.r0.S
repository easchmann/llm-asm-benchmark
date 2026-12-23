	.text
	.globl	atax
	.type	atax, @function
	.p2align	4
atax:
	# Arguments:
	#   rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp

	# Zero y.
	vxorpd	%ymm4, %ymm4, %ymm4
	xorl	%r11d, %r11d
	movq	%rsi, %rax
	andq	$-4, %rax
.Lzero_vector:
	cmpq	%rax, %r11
	jge	.Lzero_scalar
	vmovupd	%ymm4, (%r8,%r11,8)
	addq	$4, %r11
	jmp	.Lzero_vector
.Lzero_scalar:
	cmpq	%rsi, %r11
	jge	.Lzero_done
	vmovsd	%xmm4, (%r8,%r11,8)
	incq	%r11
	jmp	.Lzero_scalar

.Lzero_done:
	xorl	%r10d, %r10d

	# For each row i:
	#   t = dot(A[i,:], x)
	#   tmp[i] = t
	#   y += t * A[i,:]
.Lrow_loop:
	vxorpd	%ymm0, %ymm0, %ymm0
	vxorpd	%ymm1, %ymm1, %ymm1
	vxorpd	%ymm2, %ymm2, %ymm2
	vxorpd	%ymm3, %ymm3, %ymm3

	xorl	%r11d, %r11d
	movq	%rsi, %rax
	andq	$-16, %rax

	# Compute sixteen products per iteration using four accumulators.
.Ldot_16:
	cmpq	%rax, %r11
	jge	.Ldot_combine

	vmovupd	(%rcx,%r11,8), %ymm4
	vmulpd	(%rdx,%r11,8), %ymm4, %ymm4
	vaddpd	%ymm4, %ymm0, %ymm0

	vmovupd	32(%rcx,%r11,8), %ymm4
	vmulpd	32(%rdx,%r11,8), %ymm4, %ymm4
	vaddpd	%ymm4, %ymm1, %ymm1

	vmovupd	64(%rcx,%r11,8), %ymm4
	vmulpd	64(%rdx,%r11,8), %ymm4, %ymm4
	vaddpd	%ymm4, %ymm2, %ymm2

	vmovupd	96(%rcx,%r11,8), %ymm4
	vmulpd	96(%rdx,%r11,8), %ymm4, %ymm4
	vaddpd	%ymm4, %ymm3, %ymm3

	addq	$16, %r11
	jmp	.Ldot_16

.Ldot_combine:
	vaddpd	%ymm1, %ymm0, %ymm0
	vaddpd	%ymm3, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0

	movq	%rsi, %rax
	andq	$-4, %rax

	# Handle remaining groups of four elements.
.Ldot_4:
	cmpq	%rax, %r11
	jge	.Ldot_reduce
	vmovupd	(%rcx,%r11,8), %ymm4
	vmulpd	(%rdx,%r11,8), %ymm4, %ymm4
	vaddpd	%ymm4, %ymm0, %ymm0
	addq	$4, %r11
	jmp	.Ldot_4

	# Reduce the four vector lanes to a scalar double.
.Ldot_reduce:
	vextractf128	$1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0
	vunpckhpd	%xmm0, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0

	# Scalar dot-product tail.
.Ldot_scalar:
	cmpq	%rsi, %r11
	jge	.Ldot_done
	vmovsd	(%rdx,%r11,8), %xmm2
	vmulsd	(%rcx,%r11,8), %xmm2, %xmm2
	vaddsd	%xmm2, %xmm0, %xmm0
	incq	%r11
	jmp	.Ldot_scalar

.Ldot_done:
	vmovsd	%xmm0, (%r9,%r10,8)
	vbroadcastsd	(%r9,%r10,8), %ymm1

	xorl	%r11d, %r11d
	movq	%rsi, %rax
	andq	$-4, %rax

	# y[j:j+4] += t * A[i,j:j+4].
.Lupdate_4:
	cmpq	%rax, %r11
	jge	.Lupdate_scalar
	vmovupd	(%rdx,%r11,8), %ymm2
	vmovupd	(%r8,%r11,8), %ymm3
	vmulpd	%ymm1, %ymm2, %ymm2
	vaddpd	%ymm3, %ymm2, %ymm2
	vmovupd	%ymm2, (%r8,%r11,8)
	addq	$4, %r11
	jmp	.Lupdate_4

.Lupdate_scalar:
	cmpq	%rsi, %r11
	jge	.Lrow_done
	vmovsd	(%rdx,%r11,8), %xmm2
	vmulsd	%xmm0, %xmm2, %xmm2
	vaddsd	(%r8,%r11,8), %xmm2, %xmm2
	vmovsd	%xmm2, (%r8,%r11,8)
	incq	%r11
	jmp	.Lupdate_scalar

.Lrow_done:
	leaq	(%rdx,%rsi,8), %rdx
	incq	%r10
	cmpq	%rdi, %r10
	jl	.Lrow_loop

	vzeroupper
	ret
	.size	atax, .-atax

	.section	.note.GNU-stack,"",@progbits
