	.text
	.globl	bicg
	.type	bicg, @function
bicg:
	# Load the seventh argument, r, from the stack.
	movq	8(%rsp), %r10

	# r11 = largest multiple of four not exceeding m.
	movq	%rdi, %r11
	andq	$-4, %r11

	# Initialize s[0..m-1] to zero.
	vxorpd	%ymm0, %ymm0, %ymm0
	xorl	%eax, %eax

.Linit_vector:
	cmpq	%r11, %rax
	jae	.Linit_scalar
	vmovupd	%ymm0, (%rcx,%rax,8)
	addq	$4, %rax
	jmp	.Linit_vector

.Linit_scalar:
	cmpq	%rdi, %rax
	jae	.Lrow_loop
	vmovsd	%xmm0, (%rcx,%rax,8)
	incq	%rax
	jmp	.Linit_scalar

.Lrow_loop:
	# Start q[i]'s dot product and broadcast r[i].
	vxorpd	%ymm0, %ymm0, %ymm0
	vbroadcastsd	(%r10), %ymm1
	xorl	%eax, %eax

.Linner_vector:
	cmpq	%r11, %rax
	jae	.Lreduce_q

	# Load A[i][j..j+3] and accumulate A[i][j]*p[j] into q.
	vmovupd	(%rdx,%rax,8), %ymm2
	vmovupd	(%r9,%rax,8), %ymm3
	vmulpd	%ymm3, %ymm2, %ymm3
	vaddpd	%ymm3, %ymm0, %ymm0

	# Update s[j..j+3] using the same A values.
	vmulpd	%ymm1, %ymm2, %ymm2
	vmovupd	(%rcx,%rax,8), %ymm3
	vaddpd	%ymm2, %ymm3, %ymm3
	vmovupd	%ymm3, (%rcx,%rax,8)

	addq	$4, %rax
	jmp	.Linner_vector

.Lreduce_q:
	# Sum the four q accumulator lanes into the low lane of xmm0.
	vextractf128	$1, %ymm0, %xmm4
	vaddpd	%xmm4, %xmm0, %xmm0
	vunpckhpd	%xmm0, %xmm0, %xmm4
	vaddsd	%xmm4, %xmm0, %xmm0

.Linner_scalar:
	cmpq	%rdi, %rax
	jae	.Lrow_done

	# q[i] += A[i][j] * p[j].
	vmovsd	(%rdx,%rax,8), %xmm2
	vmovsd	(%r9,%rax,8), %xmm3
	vmulsd	%xmm3, %xmm2, %xmm3
	vaddsd	%xmm3, %xmm0, %xmm0

	# s[j] += r[i] * A[i][j].
	vmulsd	%xmm1, %xmm2, %xmm2
	vmovsd	(%rcx,%rax,8), %xmm3
	vaddsd	%xmm2, %xmm3, %xmm3
	vmovsd	%xmm3, (%rcx,%rax,8)

	incq	%rax
	jmp	.Linner_scalar

.Lrow_done:
	vmovsd	%xmm0, (%r8)

	# Advance to the next row and its q and r elements.
	leaq	(%rdx,%rdi,8), %rdx
	addq	$8, %r8
	addq	$8, %r10
	decq	%rsi
	jnz	.Lrow_loop

	vzeroupper
	ret
	.size	bicg, .-bicg

	.section	.note.GNU-stack,"",@progbits
