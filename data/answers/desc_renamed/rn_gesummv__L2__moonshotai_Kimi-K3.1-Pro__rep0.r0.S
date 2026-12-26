	.text
	.globl	combo_matvec
	.type	combo_matvec, @function
combo_matvec:
	# Arguments:
	#   rdi = out, rsi = Q, xmm0 = b2, rdx = n
	#   rcx = work, r8 = P, xmm1 = a1, r9 = xv

	pushq	%rbx
	pushq	%r12

	# rbx = number of elements handled by four-wide vector loops.
	movq	%rdx, %rbx
	andq	$-4, %rbx

	# r12 = matrix column stride in bytes.
	movq	%rdx, %r12
	shlq	$3, %r12

	# work[0:n] = 0 and out[0:n] = 0.  They will hold P*xv and Q*xv.
	vxorpd	%xmm2, %xmm2, %xmm2
	xorl	%eax, %eax
.Lzero_vector:
	cmpq	%rbx, %rax
	jae	.Lzero_scalar
	vmovupd	%ymm2, (%rcx,%rax,8)
	vmovupd	%ymm2, (%rdi,%rax,8)
	addq	$4, %rax
	jmp	.Lzero_vector
.Lzero_scalar:
	cmpq	%rdx, %rax
	jae	.Lzero_done
	vmovsd	%xmm2, (%rcx,%rax,8)
	vmovsd	%xmm2, (%rdi,%rax,8)
	incq	%rax
	jmp	.Lzero_scalar

.Lzero_done:
	xorl	%r10d, %r10d		# r10 = column j

.Lcolumn_loop:
	# Broadcast xv[j], then accumulate column j of both products.
	vbroadcastsd	(%r9,%r10,8), %ymm2
	xorl	%eax, %eax		# rax = row i

.Lcolumn_vector:
	cmpq	%rbx, %rax
	jae	.Lcolumn_scalar

	vmovupd	(%r8,%rax,8), %ymm3
	vmulpd	%ymm2, %ymm3, %ymm3
	vmovupd	(%rcx,%rax,8), %ymm4
	vaddpd	%ymm3, %ymm4, %ymm4
	vmovupd	%ymm4, (%rcx,%rax,8)

	vmovupd	(%rsi,%rax,8), %ymm3
	vmulpd	%ymm2, %ymm3, %ymm3
	vmovupd	(%rdi,%rax,8), %ymm4
	vaddpd	%ymm3, %ymm4, %ymm4
	vmovupd	%ymm4, (%rdi,%rax,8)

	addq	$4, %rax
	jmp	.Lcolumn_vector

.Lcolumn_scalar:
	cmpq	%rdx, %rax
	jae	.Lcolumn_done

	vmovsd	(%r8,%rax,8), %xmm3
	vmulsd	%xmm2, %xmm3, %xmm3
	vaddsd	(%rcx,%rax,8), %xmm3, %xmm3
	vmovsd	%xmm3, (%rcx,%rax,8)

	vmovsd	(%rsi,%rax,8), %xmm3
	vmulsd	%xmm2, %xmm3, %xmm3
	vaddsd	(%rdi,%rax,8), %xmm3, %xmm3
	vmovsd	%xmm3, (%rdi,%rax,8)

	incq	%rax
	jmp	.Lcolumn_scalar

.Lcolumn_done:
	addq	%r12, %r8		# Next column of P.
	addq	%r12, %rsi		# Next column of Q.
	incq	%r10
	cmpq	%rdx, %r10
	jb	.Lcolumn_loop

	# out = a1 * work + b2 * out.
	vbroadcastsd	%xmm1, %ymm5
	vbroadcastsd	%xmm0, %ymm6
	xorl	%eax, %eax

.Lcombine_vector:
	cmpq	%rbx, %rax
	jae	.Lcombine_scalar
	vmovupd	(%rcx,%rax,8), %ymm2
	vmulpd	%ymm5, %ymm2, %ymm2
	vmovupd	(%rdi,%rax,8), %ymm3
	vmulpd	%ymm6, %ymm3, %ymm3
	vaddpd	%ymm3, %ymm2, %ymm2
	vmovupd	%ymm2, (%rdi,%rax,8)
	addq	$4, %rax
	jmp	.Lcombine_vector

.Lcombine_scalar:
	cmpq	%rdx, %rax
	jae	.Ldone
	vmovsd	(%rcx,%rax,8), %xmm2
	vmulsd	%xmm1, %xmm2, %xmm2
	vmovsd	(%rdi,%rax,8), %xmm3
	vmulsd	%xmm0, %xmm3, %xmm3
	vaddsd	%xmm3, %xmm2, %xmm2
	vmovsd	%xmm2, (%rdi,%rax,8)
	incq	%rax
	jmp	.Lcombine_scalar

.Ldone:
	vzeroupper
	popq	%r12
	popq	%rbx
	ret
	.size	combo_matvec, .-combo_matvec

	.section	.note.GNU-stack,"",@progbits
