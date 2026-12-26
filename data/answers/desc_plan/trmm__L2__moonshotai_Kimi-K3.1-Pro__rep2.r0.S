	.text
	.globl	trmm
	.type	trmm, @function
trmm:
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	# RBX = 8*m, the row stride of A in bytes.
	# RBP = 8*n, the row stride of B in bytes.
	movq	%rdi, %rbx
	shlq	$3, %rbx
	movq	%rsi, %rbp
	shlq	$3, %rbp

	# Keep alpha broadcast to four lanes; its low lane remains in XMM0.
	vbroadcastsd	%xmm0, %ymm0

	xorl	%r12d, %r12d		# i = 0
	movq	%rcx, %r13		# address of B row i

.Lrow_loop:
	# If the inner product is nonempty, prepare its initial pointers:
	# R14 = &A[i+1,i], R15 = &B[i+1,0].
	leaq	1(%r12), %r9
	cmpq	%rdi, %r9
	jae	.Lrow_pointers_done

	movq	%r9, %rax
	imulq	%rbx, %rax
	leaq	(%rdx,%r12,8), %r14
	addq	%rax, %r14
	leaq	(%r13,%rbp), %r15

.Lrow_pointers_done:
	xorl	%r8d, %r8d		# j = 0

.Lvector_column_test:
	movq	%rsi, %rax
	subq	%r8, %rax		# number of columns remaining
	cmpq	$4, %rax
	jb	.Lscalar_column_test

	# Accumulate B[i,j:j+4] before overwriting it.
	vmovupd	(%r13,%r8,8), %ymm1

	leaq	1(%r12), %r9		# k = i+1
	cmpq	%rdi, %r9
	jae	.Lvector_scale

	movq	%r14, %r10		# &A[k,i]
	leaq	(%r15,%r8,8), %r11	# &B[k,j]

.Lvector_inner_loop:
	vbroadcastsd	(%r10), %ymm2
	vmulpd	(%r11), %ymm2, %ymm2
	vaddpd	%ymm2, %ymm1, %ymm1

	addq	%rbx, %r10
	addq	%rbp, %r11
	incq	%r9
	cmpq	%rdi, %r9
	jb	.Lvector_inner_loop

.Lvector_scale:
	vmulpd	%ymm0, %ymm1, %ymm1
	vmovupd	%ymm1, (%r13,%r8,8)

	addq	$4, %r8
	jmp	.Lvector_column_test

.Lscalar_column_test:
	cmpq	%rsi, %r8
	jae	.Lrow_done

	vmovsd	(%r13,%r8,8), %xmm1

	leaq	1(%r12), %r9		# k = i+1
	cmpq	%rdi, %r9
	jae	.Lscalar_scale

	movq	%r14, %r10		# &A[k,i]
	leaq	(%r15,%r8,8), %r11	# &B[k,j]

.Lscalar_inner_loop:
	vmovsd	(%r10), %xmm2
	vmulsd	(%r11), %xmm2, %xmm2
	vaddsd	%xmm2, %xmm1, %xmm1

	addq	%rbx, %r10
	addq	%rbp, %r11
	incq	%r9
	cmpq	%rdi, %r9
	jb	.Lscalar_inner_loop

.Lscalar_scale:
	vmulsd	%xmm0, %xmm1, %xmm1
	vmovsd	%xmm1, (%r13,%r8,8)

	incq	%r8
	jmp	.Lscalar_column_test

.Lrow_done:
	addq	%rbp, %r13
	incq	%r12
	cmpq	%rdi, %r12
	jb	.Lrow_loop

	vzeroupper

	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret

	.size	trmm, .-trmm
	.section	.note.GNU-stack,"",@progbits
