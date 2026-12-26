	.text
	.globl	atax
	.type	atax, @function
atax:
	pushq	%rbx

	# rbx = n rounded down to a multiple of four.
	movq	%rsi, %rbx
	andq	$-4, %rbx

	# tmp[i] = dot(A[i, :], x)
	xorl	%r10d, %r10d		# i = 0
	movq	%rdx, %r11		# current row of A

.Ltmp_row:
	vxorpd	%ymm0, %ymm0, %ymm0
	xorl	%eax, %eax		# j = 0

.Ldot_vector:
	cmpq	%rbx, %rax
	jge	.Ldot_reduce
	vmovupd	(%rcx,%rax,8), %ymm1
	vmulpd	(%r11,%rax,8), %ymm1, %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0
	addq	$4, %rax
	jmp	.Ldot_vector

.Ldot_reduce:
	# Reduce the four vector lanes to one scalar.
	vextractf128	$1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0
	vunpckhpd	%xmm0, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0

.Ldot_tail:
	cmpq	%rsi, %rax
	jge	.Ldot_store
	vmovsd	(%rcx,%rax,8), %xmm1
	vmulsd	(%r11,%rax,8), %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	incq	%rax
	jmp	.Ldot_tail

.Ldot_store:
	vmovsd	%xmm0, (%r9,%r10,8)
	leaq	(%r11,%rsi,8), %r11
	incq	%r10
	cmpq	%rdi, %r10
	jl	.Ltmp_row

	# y[0:n] = 0
	vxorpd	%ymm0, %ymm0, %ymm0
	xorl	%eax, %eax

.Lzero_vector:
	cmpq	%rbx, %rax
	jge	.Lzero_tail
	vmovupd	%ymm0, (%r8,%rax,8)
	addq	$4, %rax
	jmp	.Lzero_vector

.Lzero_tail:
	cmpq	%rsi, %rax
	jge	.Lzero_done
	vmovsd	%xmm0, (%r8,%rax,8)
	incq	%rax
	jmp	.Lzero_tail

.Lzero_done:
	# y += A[i, :] * tmp[i], for every row i.
	xorl	%r10d, %r10d
	movq	%rdx, %r11

.Ly_row:
	vbroadcastsd	(%r9,%r10,8), %ymm0
	xorl	%eax, %eax

.Ly_vector:
	cmpq	%rbx, %rax
	jge	.Ly_tail
	vmovupd	(%r8,%rax,8), %ymm1
	vmulpd	(%r11,%rax,8), %ymm0, %ymm2
	vaddpd	%ymm2, %ymm1, %ymm1
	vmovupd	%ymm1, (%r8,%rax,8)
	addq	$4, %rax
	jmp	.Ly_vector

.Ly_tail:
	cmpq	%rsi, %rax
	jge	.Ly_next_row
	vmovsd	(%r8,%rax,8), %xmm1
	vmulsd	(%r11,%rax,8), %xmm0, %xmm2
	vaddsd	%xmm2, %xmm1, %xmm1
	vmovsd	%xmm1, (%r8,%rax,8)
	incq	%rax
	jmp	.Ly_tail

.Ly_next_row:
	leaq	(%r11,%rsi,8), %r11
	incq	%r10
	cmpq	%rdi, %r10
	jl	.Ly_row

	vzeroupper
	popq	%rbx
	ret
	.size	atax, .-atax

	.section	.note.GNU-stack,"",@progbits
