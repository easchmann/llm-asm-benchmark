	.text
	.globl	syrk
	.type	syrk, @function
syrk:
	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	# r12 = n, r13 = m
	# r15 = A base, r10 = current C row
	# r9 = current A[i] row, r8 = i
	movq	%rdi, %r12
	movq	%rsi, %r13
	movq	%rcx, %r15
	movq	%rdx, %r10

	# Row strides in bytes.
	movq	%rsi, %rbx
	shlq	$3, %rbx
	movq	%rdi, %rbp
	shlq	$3, %rbp

	# Largest multiple of four not exceeding m.
	movq	%r13, %r14
	andq	$-4, %r14

	movq	%r15, %r9
	xorl	%r8d, %r8d

.Louter_row:
	xorl	%r11d, %r11d		# j = 0
	movq	%r15, %rax		# A[j]

	# Compute four consecutive j values together whenever possible.
.Lfour_test:
	movq	%r8, %rcx
	subq	%r11, %rcx
	cmpq	$3, %rcx
	jl	.Lremaining_test

	leaq	(%rax,%rbx), %rdx	# A[j+1]
	leaq	(%rdx,%rbx), %rsi	# A[j+2]
	leaq	(%rsi,%rbx), %rdi	# A[j+3]

	vxorpd	%ymm2, %ymm2, %ymm2
	vxorpd	%ymm3, %ymm3, %ymm3
	vxorpd	%ymm4, %ymm4, %ymm4
	vxorpd	%ymm5, %ymm5, %ymm5
	xorl	%ecx, %ecx		# k = 0

.Lfour_vector_test:
	cmpq	%r14, %rcx
	jae	.Lfour_vector_done

	vmovupd	(%r9,%rcx,8), %ymm6

	vmulpd	(%rax,%rcx,8), %ymm6, %ymm7
	vaddpd	%ymm7, %ymm2, %ymm2

	vmulpd	(%rdx,%rcx,8), %ymm6, %ymm7
	vaddpd	%ymm7, %ymm3, %ymm3

	vmulpd	(%rsi,%rcx,8), %ymm6, %ymm7
	vaddpd	%ymm7, %ymm4, %ymm4

	vmulpd	(%rdi,%rcx,8), %ymm6, %ymm7
	vaddpd	%ymm7, %ymm5, %ymm5

	addq	$4, %rcx
	jmp	.Lfour_vector_test

.Lfour_vector_done:
	# Horizontally reduce the four dot-product accumulators.
	vextractf128	$1, %ymm2, %xmm6
	vaddpd	%xmm6, %xmm2, %xmm2
	vunpckhpd	%xmm2, %xmm2, %xmm6
	vaddsd	%xmm6, %xmm2, %xmm2

	vextractf128	$1, %ymm3, %xmm6
	vaddpd	%xmm6, %xmm3, %xmm3
	vunpckhpd	%xmm3, %xmm3, %xmm6
	vaddsd	%xmm6, %xmm3, %xmm3

	vextractf128	$1, %ymm4, %xmm6
	vaddpd	%xmm6, %xmm4, %xmm4
	vunpckhpd	%xmm4, %xmm4, %xmm6
	vaddsd	%xmm6, %xmm4, %xmm4

	vextractf128	$1, %ymm5, %xmm6
	vaddpd	%xmm6, %xmm5, %xmm5
	vunpckhpd	%xmm5, %xmm5, %xmm6
	vaddsd	%xmm6, %xmm5, %xmm5

	# Scalar k tail, shared by all four dot products.
.Lfour_tail_test:
	cmpq	%r13, %rcx
	jae	.Lfour_update

	vmovsd	(%r9,%rcx,8), %xmm6

	vmulsd	(%rax,%rcx,8), %xmm6, %xmm7
	vaddsd	%xmm7, %xmm2, %xmm2

	vmulsd	(%rdx,%rcx,8), %xmm6, %xmm7
	vaddsd	%xmm7, %xmm3, %xmm3

	vmulsd	(%rsi,%rcx,8), %xmm6, %xmm7
	vaddsd	%xmm7, %xmm4, %xmm4

	vmulsd	(%rdi,%rcx,8), %xmm6, %xmm7
	vaddsd	%xmm7, %xmm5, %xmm5

	incq	%rcx
	jmp	.Lfour_tail_test

.Lfour_update:
	# C[i][j+t] = beta*C[i][j+t] + alpha*dot_t.
	vmulsd	%xmm0, %xmm2, %xmm2
	vmovsd	0(%r10,%r11,8), %xmm6
	vmulsd	%xmm1, %xmm6, %xmm6
	vaddsd	%xmm6, %xmm2, %xmm2
	vmovsd	%xmm2, 0(%r10,%r11,8)

	vmulsd	%xmm0, %xmm3, %xmm3
	vmovsd	8(%r10,%r11,8), %xmm6
	vmulsd	%xmm1, %xmm6, %xmm6
	vaddsd	%xmm6, %xmm3, %xmm3
	vmovsd	%xmm3, 8(%r10,%r11,8)

	vmulsd	%xmm0, %xmm4, %xmm4
	vmovsd	16(%r10,%r11,8), %xmm6
	vmulsd	%xmm1, %xmm6, %xmm6
	vaddsd	%xmm6, %xmm4, %xmm4
	vmovsd	%xmm4, 16(%r10,%r11,8)

	vmulsd	%xmm0, %xmm5, %xmm5
	vmovsd	24(%r10,%r11,8), %xmm6
	vmulsd	%xmm1, %xmm6, %xmm6
	vaddsd	%xmm6, %xmm5, %xmm5
	vmovsd	%xmm5, 24(%r10,%r11,8)

	addq	$4, %r11
	leaq	(%rax,%rbx,4), %rax
	jmp	.Lfour_test

.Lremaining_test:
	cmpq	%r8, %r11
	jg	.Lrow_done

	# One remaining dot product.  Use two vector accumulators and
	# process eight elements per iteration.
	vxorpd	%ymm2, %ymm2, %ymm2
	vxorpd	%ymm3, %ymm3, %ymm3
	xorl	%ecx, %ecx

	movq	%r13, %rdx
	andq	$-8, %rdx

.Lsingle_eight_test:
	cmpq	%rdx, %rcx
	jae	.Lsingle_eight_done

	vmovupd	(%r9,%rcx,8), %ymm6
	vmulpd	(%rax,%rcx,8), %ymm6, %ymm6
	vaddpd	%ymm6, %ymm2, %ymm2

	vmovupd	32(%r9,%rcx,8), %ymm6
	vmulpd	32(%rax,%rcx,8), %ymm6, %ymm6
	vaddpd	%ymm6, %ymm3, %ymm3

	addq	$8, %rcx
	jmp	.Lsingle_eight_test

.Lsingle_eight_done:
	vaddpd	%ymm3, %ymm2, %ymm2

.Lsingle_four_test:
	cmpq	%r14, %rcx
	jae	.Lsingle_reduce

	vmovupd	(%r9,%rcx,8), %ymm6
	vmulpd	(%rax,%rcx,8), %ymm6, %ymm6
	vaddpd	%ymm6, %ymm2, %ymm2
	addq	$4, %rcx
	jmp	.Lsingle_four_test

.Lsingle_reduce:
	vextractf128	$1, %ymm2, %xmm6
	vaddpd	%xmm6, %xmm2, %xmm2
	vunpckhpd	%xmm2, %xmm2, %xmm6
	vaddsd	%xmm6, %xmm2, %xmm2

.Lsingle_tail_test:
	cmpq	%r13, %rcx
	jae	.Lsingle_update

	vmovsd	(%r9,%rcx,8), %xmm6
	vmulsd	(%rax,%rcx,8), %xmm6, %xmm6
	vaddsd	%xmm6, %xmm2, %xmm2
	incq	%rcx
	jmp	.Lsingle_tail_test

.Lsingle_update:
	vmulsd	%xmm0, %xmm2, %xmm2
	vmovsd	(%r10,%r11,8), %xmm6
	vmulsd	%xmm1, %xmm6, %xmm6
	vaddsd	%xmm6, %xmm2, %xmm2
	vmovsd	%xmm2, (%r10,%r11,8)

	incq	%r11
	addq	%rbx, %rax
	jmp	.Lremaining_test

.Lrow_done:
	incq	%r8
	addq	%rbx, %r9
	addq	%rbp, %r10
	cmpq	%r12, %r8
	jl	.Louter_row

	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

	.size	syrk, .-syrk
	.section	.note.GNU-stack,"",@progbits
