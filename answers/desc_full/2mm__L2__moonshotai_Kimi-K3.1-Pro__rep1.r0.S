	.text
	.globl	mm2
	.type	mm2, @function

mm2:
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	# Preserve the dimensions and frequently used pointers.
	movq	%rdi, %r12		# ni
	movq	%rsi, %r13		# nj
	movq	%rdx, %r14		# nk
	movq	%rcx, %r15		# nl
	movq	%r8, %rbx		# tmp base
	movq	16(%rbp), %r8		# B base; A is already in %r9

	# Replicate alpha and beta across four double-precision lanes.
	# The low lanes of xmm15 and xmm14 also serve as scalar copies.
	vmovddup	%xmm0, %xmm15
	vinsertf128	$1, %xmm15, %ymm15, %ymm15
	vmovddup	%xmm1, %xmm14
	vinsertf128	$1, %xmm14, %ymm14, %ymm14

	#
	# First product:
	#     tmp[i,j] = alpha * sum_k A[i,k] * B[k,j]
	#
	# %r9  = current row of A
	# %rsi = current row of tmp
	# %rdi = i
	# %rax = j
	# %r10 = largest vectorizable j bound (nj rounded down to a multiple of 4)
	#
	movq	%r13, %r10
	andq	$-4, %r10
	movq	%rbx, %rsi
	xorl	%edi, %edi

.Ltmp_row:
	xorl	%eax, %eax

.Ltmp_vector_test:
	cmpq	%r10, %rax
	jae	.Ltmp_scalar_test

	vxorpd	%ymm2, %ymm2, %ymm2
	movq	%r9, %rdx		# &A[i,0]
	leaq	(%r8,%rax,8), %rcx	# &B[0,j]
	movq	%r14, %r11		# k countdown

.Ltmp_vector_k:
	vbroadcastsd	(%rdx), %ymm1
	vmulpd	(%rcx), %ymm1, %ymm3
	vaddpd	%ymm3, %ymm2, %ymm2
	addq	$8, %rdx
	leaq	(%rcx,%r13,8), %rcx	# next row of B, same columns
	decq	%r11
	jnz	.Ltmp_vector_k

	vmulpd	%ymm15, %ymm2, %ymm2
	vmovupd	%ymm2, (%rsi,%rax,8)
	addq	$4, %rax
	jmp	.Ltmp_vector_test

.Ltmp_scalar_test:
	cmpq	%r13, %rax
	jae	.Ltmp_row_done

	vxorpd	%xmm2, %xmm2, %xmm2
	movq	%r9, %rdx
	leaq	(%r8,%rax,8), %rcx
	movq	%r14, %r11

.Ltmp_scalar_k:
	vmovsd	(%rdx), %xmm1
	vmulsd	(%rcx), %xmm1, %xmm3
	vaddsd	%xmm3, %xmm2, %xmm2
	addq	$8, %rdx
	leaq	(%rcx,%r13,8), %rcx
	decq	%r11
	jnz	.Ltmp_scalar_k

	vmulsd	%xmm15, %xmm2, %xmm2
	vmovsd	%xmm2, (%rsi,%rax,8)
	incq	%rax
	jmp	.Ltmp_scalar_test

.Ltmp_row_done:
	leaq	(%r9,%r14,8), %r9	# next row of A
	leaq	(%rsi,%r13,8), %rsi	# next row of tmp
	incq	%rdi
	cmpq	%r12, %rdi
	jb	.Ltmp_row

	#
	# Second product and output update:
	#     D[i,l] = beta * D[i,l] + sum_j tmp[i,j] * C[j,l]
	#
	# %r8  = C base
	# %r9  = current row of D
	# %rsi = current row of tmp
	# %rdi = i
	# %rax = l
	# %r10 = nl rounded down to a multiple of 4
	#
	movq	24(%rbp), %r8		# C base
	movq	32(%rbp), %r9		# D base
	movq	%rbx, %rsi
	movq	%r15, %r10
	andq	$-4, %r10
	xorl	%edi, %edi

.Lout_row:
	xorl	%eax, %eax

.Lout_vector_test:
	cmpq	%r10, %rax
	jae	.Lout_scalar_test

	vmovupd	(%r9,%rax,8), %ymm2
	vmulpd	%ymm14, %ymm2, %ymm2	# beta * old D values
	movq	%rsi, %rdx		# &tmp[i,0]
	leaq	(%r8,%rax,8), %rcx	# &C[0,l]
	movq	%r13, %r11		# j countdown

.Lout_vector_j:
	vbroadcastsd	(%rdx), %ymm1
	vmulpd	(%rcx), %ymm1, %ymm3
	vaddpd	%ymm3, %ymm2, %ymm2
	addq	$8, %rdx
	leaq	(%rcx,%r15,8), %rcx	# next row of C, same columns
	decq	%r11
	jnz	.Lout_vector_j

	vmovupd	%ymm2, (%r9,%rax,8)
	addq	$4, %rax
	jmp	.Lout_vector_test

.Lout_scalar_test:
	cmpq	%r15, %rax
	jae	.Lout_row_done

	vmovsd	(%r9,%rax,8), %xmm2
	vmulsd	%xmm14, %xmm2, %xmm2
	movq	%rsi, %rdx
	leaq	(%r8,%rax,8), %rcx
	movq	%r13, %r11

.Lout_scalar_j:
	vmovsd	(%rdx), %xmm1
	vmulsd	(%rcx), %xmm1, %xmm3
	vaddsd	%xmm3, %xmm2, %xmm2
	addq	$8, %rdx
	leaq	(%rcx,%r15,8), %rcx
	decq	%r11
	jnz	.Lout_scalar_j

	vmovsd	%xmm2, (%r9,%rax,8)
	incq	%rax
	jmp	.Lout_scalar_test

.Lout_row_done:
	leaq	(%r9,%r15,8), %r9	# next row of D
	leaq	(%rsi,%r13,8), %rsi	# next row of tmp
	incq	%rdi
	cmpq	%r12, %rdi
	jb	.Lout_row

	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

	.size	mm2, .-mm2
	.section	.note.GNU-stack,"",@progbits
