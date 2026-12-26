	.text
	.globl	gemm
	.type	gemm, @function

# void gemm(long ni, long nj, long nk, double alpha, double beta,
#           double *C, const double *A, const double *B)
#
# rdi = ni (row counter), rsi = nj, rdx = nk,
# xmm0 = alpha, xmm1 = beta, rcx = C row ptr, r8 = A row ptr, r9 = B
# rbx = nj & -4, r11 = k, r10 = B row ptr, rax = j,
# ymm5 = broadcast beta, ymm2 = broadcast alpha*A[i][k], ymm3/ymm4 = temp

gemm:
	pushq	%rbx
	movq	%rsi, %rbx
	andq	$-4, %rbx		# rbx = nj & -4: end of vector part
	vbroadcastsd	%xmm1, %ymm5	# ymm5 = {beta, beta, beta, beta}

.Lrow_loop:
	# C row *= beta
	xorl	%eax, %eax		# j = 0
.Lscale_vector:
	cmpq	%rbx, %rax
	jae	.Lscale_tail
	vmovupd	(%rcx,%rax,8), %ymm3
	vmulpd	%ymm5, %ymm3, %ymm3
	vmovupd	%ymm3, (%rcx,%rax,8)
	addq	$4, %rax
	jmp	.Lscale_vector
.Lscale_tail:
	cmpq	%rsi, %rax
	jae	.Lscale_done
	vmovsd	(%rcx,%rax,8), %xmm3
	vmulsd	%xmm1, %xmm3, %xmm3
	vmovsd	%xmm3, (%rcx,%rax,8)
	addq	$1, %rax
	jmp	.Lscale_tail
.Lscale_done:

	# for k = 0 .. nk-1: C[i][j] += alpha * A[i][k] * B[k][j]
	xorl	%r11d, %r11d		# k = 0
	movq	%r9, %r10		# r10 = &B[k*nj]
.Lk_loop:
	cmpq	%rdx, %r11
	jae	.Lk_done

	vmovsd	(%r8,%r11,8), %xmm2
	vmulsd	%xmm0, %xmm2, %xmm2	# s = alpha * A[i][k] (xmm2 kept for the scalar part)
	vbroadcastsd	%xmm2, %ymm2	# ymm2 = {s, s, s, s}

	xorl	%eax, %eax		# j = 0
.Lupdate_vector:
	cmpq	%rbx, %rax
	jae	.Lupdate_tail
	vmovupd	(%r10,%rax,8), %ymm3
	vmulpd	%ymm2, %ymm3, %ymm3	# s * B[k][j..j+3]
	vmovupd	(%rcx,%rax,8), %ymm4
	vaddpd	%ymm4, %ymm3, %ymm3
	vmovupd	%ymm3, (%rcx,%rax,8)
	addq	$4, %rax
	jmp	.Lupdate_vector
.Lupdate_tail:
	cmpq	%rsi, %rax
	jae	.Lupdate_done
	vmovsd	(%r10,%rax,8), %xmm3
	vmulsd	%xmm2, %xmm3, %xmm3
	vmovsd	(%rcx,%rax,8), %xmm4
	vaddsd	%xmm4, %xmm3, %xmm3
	vmovsd	%xmm3, (%rcx,%rax,8)
	addq	$1, %rax
	jmp	.Lupdate_tail
.Lupdate_done:

	leaq	(%r10,%rsi,8), %r10	# advance to next row of B (8*nj bytes)
	incq	%r11
	jmp	.Lk_loop
.Lk_done:

	leaq	(%rcx,%rsi,8), %rcx	# advance to next row of C (8*nj bytes)
	leaq	(%r8,%rdx,8), %r8	# advance to next row of A (8*nk bytes)
	decq	%rdi
	jnz	.Lrow_loop

	vzeroupper
	popq	%rbx
	ret
	.size	gemm, .-gemm

	.section	.note.GNU-stack,"",@progbits
