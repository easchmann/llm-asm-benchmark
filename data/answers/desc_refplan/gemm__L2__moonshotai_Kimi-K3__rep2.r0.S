# gemm.S
# void gemm(long ni, long nj, long nk,
#           double alpha, double beta,
#           double *C, const double *A, const double *B)
#
# System V AMD64 calling convention:
#   rdi = ni,  rsi = nj,  rdx = nk
#   rcx = C,   r8  = A,   r9  = B
#   xmm0 = alpha,  xmm1 = beta
#
# Register use:
#   rbx  = nj & -4 (end of the 4-wide vector part over columns)   [callee-saved]
#   rdi  = remaining rows of C; rcx = current C row; r8 = current A row
#   r11  = k; r10 = current B row; rax = column index j
#   ymm5 = beta broadcast; ymm2 = alpha*A[i][k] broadcast; ymm3/ymm4 = scratch

	.text
	.globl	gemm
	.type	gemm, @function
gemm:
	pushq	%rbx
	movq	%rsi, %rbx
	andq	$-4, %rbx			# rbx = nj rounded down to a multiple of 4

	vmovddup %xmm1, %xmm5
	vinsertf128 $1, %xmm5, %ymm5, %ymm5	# ymm5 = {beta, beta, beta, beta}

.Lrow_loop:
	# ---- C[i][:] *= beta ----
	xorl	%eax, %eax			# j = 0
	cmpq	%rbx, %rax
	jae	.Lbeta_scalar
.Lbeta_vec:
	vmovupd	(%rcx,%rax,8), %ymm3
	vmulpd	%ymm5, %ymm3, %ymm3
	vmovupd	%ymm3, (%rcx,%rax,8)
	addq	$4, %rax
	cmpq	%rbx, %rax
	jb	.Lbeta_vec
.Lbeta_scalar:
	cmpq	%rsi, %rax
	jae	.Lbeta_done
	vmulsd	(%rcx,%rax,8), %xmm1, %xmm3
	vmovsd	%xmm3, (%rcx,%rax,8)
	addq	$1, %rax
	jmp	.Lbeta_scalar
.Lbeta_done:

	# ---- for k = 0..nk-1: C[i][:] += alpha*A[i][k] * B[k][:] ----
	movq	%r9, %r10			# r10 = first row of B
	xorl	%r11d, %r11d			# k = 0
.Lk_loop:
	vmulsd	(%r8,%r11,8), %xmm0, %xmm4	# xmm4 = alpha * A[i][k]
	vmovddup %xmm4, %xmm4
	vinsertf128 $1, %xmm4, %ymm4, %ymm2	# ymm2 = s broadcast (and xmm2 low = s)

	xorl	%eax, %eax			# j = 0
	cmpq	%rbx, %rax
	jae	.Lk_scalar
.Lk_vec:
	vmovupd	(%r10,%rax,8), %ymm3		# B[k][j..j+3]
	vmulpd	%ymm2, %ymm3, %ymm3		# s * B[k][j..j+3]
	vmovupd	(%rcx,%rax,8), %ymm4		# C[i][j..j+3]
	vaddpd	%ymm4, %ymm3, %ymm3
	vmovupd	%ymm3, (%rcx,%rax,8)
	addq	$4, %rax
	cmpq	%rbx, %rax
	jb	.Lk_vec
.Lk_scalar:
	cmpq	%rsi, %rax
	jae	.Lk_done
	vmovsd	(%r10,%rax,8), %xmm3		# B[k][j]
	vmulsd	%xmm2, %xmm3, %xmm3		# s * B[k][j]  (xmm2[63:0] also holds s)
	vaddsd	(%rcx,%rax,8), %xmm3, %xmm3	# += C[i][j]
	vmovsd	%xmm3, (%rcx,%rax,8)
	addq	$1, %rax
	jmp	.Lk_scalar
.Lk_done:
	addq	$1, %r11
	leaq	(%r10,%rsi,8), %r10		# advance to next row of B
	cmpq	%rdx, %r11
	jb	.Lk_loop

	leaq	(%rcx,%rsi,8), %rcx		# advance to next row of C
	leaq	(%r8,%rdx,8), %r8		# advance to next row of A
	subq	$1, %rdi
	jne	.Lrow_loop

	popq	%rbx
	vzeroupper
	ret
	.size	gemm, .-gemm

	.section	.note.GNU-stack,"",@progbits
