	.text
	.globl	gemm
	.type	gemm, @function
# void gemm(long ni, long nj, long nk, double alpha, double beta,
#           double *C, const double *A, const double *B)
# rdi=ni, rsi=nj, rdx=nk, xmm0=alpha, xmm1=beta, rcx=C, r8=A, r9=B
gemm:
	pushq	%rbp
	pushq	%rbx

	# rbx = nj & -4: end of the 4-wide vector part over columns
	movq	%rsi, %rbx
	andq	$-4, %rbx
	# rbp = 8*nj: byte pitch of one row of B / C
	leaq	(,%rsi,8), %rbp

	# ymm5 = beta in all four lanes (xmm0/xmm1 stay intact for scalar use)
	vunpcklpd	%xmm1, %xmm1, %xmm5
	vinsertf128	$1, %xmm5, %ymm5, %ymm5

	# rdi counts remaining rows; rcx = current C row; r8 = current A entry
.Lrow_loop:
	# ---- C[i][:] *= beta ----
	xorl	%eax, %eax		# j = 0
.Lscale_vec:
	cmpq	%rbx, %rax
	jae	.Lscale_scalar
	vmovupd	(%rcx,%rax,8), %ymm3
	vmulpd	%ymm5, %ymm3, %ymm3
	vmovupd	%ymm3, (%rcx,%rax,8)
	addq	$4, %rax
	jmp	.Lscale_vec
.Lscale_scalar:
	cmpq	%rsi, %rax
	jae	.Lk_setup
	vmulsd	(%rcx,%rax,8), %xmm1, %xmm3
	vmovsd	%xmm3, (%rcx,%rax,8)
	addq	$1, %rax
	jmp	.Lscale_scalar

	# ---- for k: C[i][:] += (alpha * A[i][k]) * B[k][:] ----
.Lk_setup:
	xorl	%r11d, %r11d		# k = 0
	movq	%r9, %r10		# r10 = row k of B
.Lk_loop:
	cmpq	%rdx, %r11
	jae	.Lrow_next
	# s = alpha * A[i][k]; broadcast into ymm2 (low lane in xmm2)
	vmulsd	(%r8), %xmm0, %xmm2
	addq	$8, %r8			# advance along row i of A
	vunpcklpd	%xmm2, %xmm2, %xmm2
	vinsertf128	$1, %xmm2, %ymm2, %ymm2
	# vector part over columns
	xorl	%eax, %eax		# j = 0
.Lk_vec:
	cmpq	%rbx, %rax
	jae	.Lk_scalar
	vmovupd	(%r10,%rax,8), %ymm3	# B[k][j..j+3]
	vmulpd	%ymm2, %ymm3, %ymm3
	vmovupd	(%rcx,%rax,8), %ymm4	# C[i][j..j+3]
	vaddpd	%ymm3, %ymm4, %ymm4
	vmovupd	%ymm4, (%rcx,%rax,8)
	addq	$4, %rax
	jmp	.Lk_vec
	# scalar tail over columns
.Lk_scalar:
	cmpq	%rsi, %rax
	jae	.Lk_next
	vmovsd	(%r10,%rax,8), %xmm3
	vmulsd	%xmm2, %xmm3, %xmm3
	vaddsd	(%rcx,%rax,8), %xmm3, %xmm3
	vmovsd	%xmm3, (%rcx,%rax,8)
	addq	$1, %rax
	jmp	.Lk_scalar
.Lk_next:
	addq	%rbp, %r10		# next row of B
	addq	$1, %r11
	jmp	.Lk_loop

.Lrow_next:
	addq	%rbp, %rcx		# next row of C (A row already advanced)
	decq	%rdi
	jne	.Lrow_loop

	vzeroupper
	popq	%rbx
	popq	%rbp
	ret
	.size	gemm, .-gemm
	.section .note.GNU-stack,"",@progbits
