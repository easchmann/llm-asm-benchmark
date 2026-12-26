	.text
	.globl	bicg
	.type	bicg, @function
bicg:
	# Load the seventh argument, r, from the stack.
	movq	8(%rsp), %r10

	# r11 = m rounded down to a multiple of four.
	movq	%rdi, %r11
	andq	$-4, %r11

	# Clear s[0..m-1].
	vxorpd	%ymm0, %ymm0, %ymm0
	xorl	%eax, %eax
.Lclear_vector:
	cmpq	%r11, %rax
	jae	.Lclear_scalar
	vmovupd	%ymm0, (%rcx,%rax,8)
	addq	$4, %rax
	jmp	.Lclear_vector

.Lclear_scalar:
	cmpq	%rdi, %rax
	jae	.Lrow_loop
	vmovsd	%xmm0, (%rcx,%rax,8)
	incq	%rax
	jmp	.Lclear_scalar

	# Process one row of A per iteration.
.Lrow_loop:
	vxorpd	%ymm2, %ymm2, %ymm2       # Partial dot product for q[i].
	vbroadcastsd	(%r10), %ymm3       # r[i], replicated four times.
	xorl	%eax, %eax               # j = 0

.Lrow_vector:
	cmpq	%r11, %rax
	jae	.Lreduce_dot

	vmovupd	(%rdx,%rax,8), %ymm4      # A[i][j..j+3]

	# Accumulate A[i][j] * p[j] into the dot product.
	vmulpd	(%r9,%rax,8), %ymm4, %ymm5
	vaddpd	%ymm5, %ymm2, %ymm2

	# Accumulate A[i][j] * r[i] into s[j].
	vmulpd	%ymm3, %ymm4, %ymm5
	vaddpd	(%rcx,%rax,8), %ymm5, %ymm5
	vmovupd	%ymm5, (%rcx,%rax,8)

	addq	$4, %rax
	jmp	.Lrow_vector

.Lreduce_dot:
	# Reduce the four double-precision lanes of ymm2.
	vextractf128	$1, %ymm2, %xmm4
	vaddpd	%xmm4, %xmm2, %xmm2
	vunpckhpd	%xmm2, %xmm2, %xmm4
	vaddsd	%xmm4, %xmm2, %xmm2

.Lrow_scalar:
	cmpq	%rdi, %rax
	jae	.Lstore_q

	vmovsd	(%rdx,%rax,8), %xmm4      # A[i][j]

	# Add A[i][j] * p[j] to the dot product.
	vmulsd	(%r9,%rax,8), %xmm4, %xmm5
	vaddsd	%xmm5, %xmm2, %xmm2

	# Add A[i][j] * r[i] to s[j].
	vmulsd	%xmm3, %xmm4, %xmm5
	vaddsd	(%rcx,%rax,8), %xmm5, %xmm5
	vmovsd	%xmm5, (%rcx,%rax,8)

	incq	%rax
	jmp	.Lrow_scalar

.Lstore_q:
	vmovsd	%xmm2, (%r8)

	# Advance to the next row.
	leaq	(%rdx,%rdi,8), %rdx
	addq	$8, %r10
	addq	$8, %r8
	decq	%rsi
	jne	.Lrow_loop

	vzeroupper
	ret
	.size	bicg, .-bicg

	.section	.note.GNU-stack,"",@progbits
