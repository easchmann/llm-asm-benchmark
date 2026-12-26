	.text
	.globl	trmm
	.type	trmm, @function
trmm:
	pushq	%rbx
	pushq	%r12

	# ymm0 = [alpha, alpha, alpha, alpha]
	vbroadcastsd	%xmm0, %ymm0

	# r12 = number of columns handled by the four-wide vector loops
	movq	%rsi, %r12
	andq	$-4, %r12

	xorl	%r9d, %r9d		# i = 0
	movq	%rcx, %r8		# r8 = &B[i][0]

.Lrow_loop:
	# Accumulate row i using rows k = i+1, ..., m-1.
	leaq	1(%r9), %r11		# k = i + 1
	cmpq	%rdi, %r11
	jge	.Lscale_begin

	# rax = &A[k][i]
	movq	%r11, %rax
	imulq	%rdi, %rax
	addq	%r9, %rax
	leaq	(%rdx,%rax,8), %rax

	# r10 = &B[k][0], initially row i+1
	leaq	(%r8,%rsi,8), %r10

.Laccum_k:
	vbroadcastsd	(%rax), %ymm2
	xorl	%ebx, %ebx		# j = 0

	cmpq	%r12, %rbx
	jge	.Laccum_scalar_loop

.Laccum_vector_loop:
	vmovupd	(%r10,%rbx,8), %ymm3
	vmulpd	%ymm2, %ymm3, %ymm3
	vmovupd	(%r8,%rbx,8), %ymm4
	vaddpd	%ymm3, %ymm4, %ymm4
	vmovupd	%ymm4, (%r8,%rbx,8)

	addq	$4, %rbx
	cmpq	%r12, %rbx
	jl	.Laccum_vector_loop

.Laccum_scalar_loop:
	cmpq	%rsi, %rbx
	jge	.Laccum_next_k

	vmovsd	(%r10,%rbx,8), %xmm3
	vmulsd	%xmm2, %xmm3, %xmm3
	vmovsd	(%r8,%rbx,8), %xmm4
	vaddsd	%xmm3, %xmm4, %xmm4
	vmovsd	%xmm4, (%r8,%rbx,8)

	incq	%rbx
	jmp	.Laccum_scalar_loop

.Laccum_next_k:
	incq	%r11
	leaq	(%rax,%rdi,8), %rax	# next row of A, same column
	leaq	(%r10,%rsi,8), %r10	# next row of B
	cmpq	%rdi, %r11
	jl	.Laccum_k

.Lscale_begin:
	# Multiply the completed result row by alpha.
	xorl	%ebx, %ebx
	cmpq	%r12, %rbx
	jge	.Lscale_scalar_loop

.Lscale_vector_loop:
	vmovupd	(%r8,%rbx,8), %ymm3
	vmulpd	%ymm0, %ymm3, %ymm3
	vmovupd	%ymm3, (%r8,%rbx,8)

	addq	$4, %rbx
	cmpq	%r12, %rbx
	jl	.Lscale_vector_loop

.Lscale_scalar_loop:
	cmpq	%rsi, %rbx
	jge	.Lnext_row

	vmovsd	(%r8,%rbx,8), %xmm3
	vmulsd	%xmm0, %xmm3, %xmm3
	vmovsd	%xmm3, (%r8,%rbx,8)

	incq	%rbx
	jmp	.Lscale_scalar_loop

.Lnext_row:
	incq	%r9
	leaq	(%r8,%rsi,8), %r8
	cmpq	%rdi, %r9
	jl	.Lrow_loop

	vzeroupper
	popq	%r12
	popq	%rbx
	ret
	.size	trmm, .-trmm

	.section	.note.GNU-stack,"",@progbits
