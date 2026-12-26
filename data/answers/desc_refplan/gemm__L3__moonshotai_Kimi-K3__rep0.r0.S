	.text
	.globl	gemm
	.type	gemm, @function

# void gemm(long ni, long nj, long nk, double alpha, double beta,
#           double *C, const double *A, const double *B)
#
# Arguments (System V AMD64):
#   rdi = ni, rsi = nj, rdx = nk
#   xmm0 = alpha, xmm1 = beta
#   rcx = C, r8 = A, r9 = B
#
# Register use:
#   rbx  = nj & -4            (end of the 4-wide vector part over columns)
#   rdi  = rows of C still to process
#   rcx  = current row of C   (byte pointer, += 8*nj per row)
#   r8   = current row of A   (byte pointer, += 8*nk per row)
#   r10  = current row of B   (byte pointer, += 8*nj per k)
#   r11  = k
#   rax  = column index j
#   ymm5 = beta broadcast to 4 lanes
#   ymm2 = alpha * A[i][k] broadcast to 4 lanes (xmm2 scalar copy)
#   ymm3/xmm3 = temporaries

gemm:
	pushq	%rbx

	movq	%rsi, %rbx
	andq	$-4, %rbx		# rbx = nj rounded down to a multiple of 4

	vbroadcastsd	%xmm1, %ymm5	# ymm5 = {beta, beta, beta, beta}

.Lrow_loop:
	# ---- scale the current row of C by beta ----
	xorq	%rax, %rax		# j = 0
.Lscale_vec:
	cmpq	%rbx, %rax
	jge	.Lscale_vec_end
	vmovupd	(%rcx,%rax,8), %ymm3
	vmulpd	%ymm5, %ymm3, %ymm3	# C[i][j..j+3] *= beta
	vmovupd	%ymm3, (%rcx,%rax,8)
	addq	$4, %rax
	jmp	.Lscale_vec
.Lscale_vec_end:
.Lscale_scalar:
	cmpq	%rsi, %rax
	jge	.Lscale_scalar_end
	vmovsd	(%rcx,%rax,8), %xmm3
	vmulsd	%xmm3, %xmm1, %xmm3	# C[i][j] *= beta
	vmovsd	%xmm3, (%rcx,%rax,8)
	addq	$1, %rax
	jmp	.Lscale_scalar
.Lscale_scalar_end:

	# ---- for each k: C row += alpha * A[i][k] * B row k ----
	xorq	%r11, %r11		# k = 0
	movq	%r9, %r10		# r10 = &B[0][0]
.Lk_loop:
	cmpq	%rdx, %r11
	jge	.Lk_end

	vmulsd	(%r8,%r11,8), %xmm0, %xmm2	# xmm2 = alpha * A[i][k]
	vbroadcastsd	%xmm2, %ymm2		# ymm2 = s in all four lanes

	xorq	%rax, %rax		# j = 0
.Lcol_vec:
	cmpq	%rbx, %rax
	jge	.Lcol_vec_end
	vmovupd	(%r10,%rax,8), %ymm3
	vmulpd	%ymm2, %ymm3, %ymm3	# s * B[k][j..j+3]
	vaddpd	(%rcx,%rax,8), %ymm3, %ymm3
	vmovupd	%ymm3, (%rcx,%rax,8)
	addq	$4, %rax
	jmp	.Lcol_vec
.Lcol_vec_end:
.Lcol_scalar:
	cmpq	%rsi, %rax
	jge	.Lcol_scalar_end
	vmovsd	(%r10,%rax,8), %xmm3
	vmulsd	%xmm2, %xmm3, %xmm3	# s * B[k][j]
	vaddsd	(%rcx,%rax,8), %xmm3, %xmm3
	vmovsd	%xmm3, (%rcx,%rax,8)
	addq	$1, %rax
	jmp	.Lcol_scalar
.Lcol_scalar_end:

	leaq	(%r10,%rsi,8), %r10	# advance to row k+1 of B
	addq	$1, %r11
	jmp	.Lk_loop
.Lk_end:

	# advance to the next row of C and of A
	leaq	(%rcx,%rsi,8), %rcx
	leaq	(%r8,%rdx,8), %r8
	subq	$1, %rdi
	jne	.Lrow_loop

	popq	%rbx
	vzeroupper
	ret

	.size	gemm, .-gemm
	.section	.note.GNU-stack,"",@progbits
