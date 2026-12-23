	.text
	.globl	gemm
	.type	gemm, @function

# void gemm(long ni, long nj, long nk, double alpha, double beta,
#           double *C, const double *A, const double *B)
#
#   rdi = ni, rsi = nj, rdx = nk
#   xmm0 = alpha, xmm1 = beta
#   rcx = C, r8 = A, r9 = B
#
# Computes C = alpha * A * B + beta * C  (all matrices row-major).
#
# Strategy: for each i, scale row C[i][:] by beta, then for each k
# accumulate (alpha * A[i][k]) * B[k][:] into C[i][:].  The innermost
# loop over columns j is vectorized 4 doubles at a time with AVX,
# with a scalar cleanup loop for the remaining nj % 4 columns.

gemm:
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	# ymm15 = alpha broadcast, ymm14 = beta broadcast
	vbroadcastsd	%xmm0, %ymm15
	vbroadcastsd	%xmm1, %ymm14

	# r14 = nj rounded down to a multiple of 4
	movq	%rsi, %r14
	andq	$-4, %r14

	xorq	%r10, %r10		# i = 0
.Li_loop:
	cmpq	%rdi, %r10
	jge	.Ldone

	# r12 = &C[i][0],  r13 = &A[i][0]
	movq	%r10, %rax
	imulq	%rsi, %rax
	leaq	(%rcx,%rax,8), %r12
	movq	%r10, %rax
	imulq	%rdx, %rax
	leaq	(%r8,%rax,8), %r13

	# ---- C[i][:] *= beta ----
	xorq	%rax, %rax		# j = 0
.Lbeta_vec4:
	cmpq	%r14, %rax
	jge	.Lbeta_scalar
	vmovupd	(%r12,%rax,8), %ymm1
	vmulpd	%ymm14, %ymm1, %ymm1
	vmovupd	%ymm1, (%r12,%rax,8)
	addq	$4, %rax
	jmp	.Lbeta_vec4
.Lbeta_scalar:
	cmpq	%rsi, %rax
	jge	.Lbeta_done
	vmovsd	(%r12,%rax,8), %xmm1
	vmulsd	%xmm14, %xmm1, %xmm1
	vmovsd	%xmm1, (%r12,%rax,8)
	incq	%rax
	jmp	.Lbeta_scalar
.Lbeta_done:

	# ---- for each k: C[i][:] += (alpha*A[i][k]) * B[k][:] ----
	xorq	%r11, %r11		# k = 0
.Lk_loop:
	cmpq	%rdx, %r11
	jge	.Lk_done

	# ymm1 = broadcast(alpha * A[i][k])
	vmovsd	(%r13,%r11,8), %xmm0
	vmulsd	%xmm15, %xmm0, %xmm0
	vbroadcastsd	%xmm0, %ymm1

	# r15 = &B[k][0]
	movq	%r11, %rax
	imulq	%rsi, %rax
	leaq	(%r9,%rax,8), %r15

	xorq	%rax, %rax		# j = 0
.Lj_vec4:
	cmpq	%r14, %rax
	jge	.Lj_scalar
	vmovupd	(%r15,%rax,8), %ymm2
	vmulpd	%ymm1, %ymm2, %ymm2
	vaddpd	(%r12,%rax,8), %ymm2, %ymm2
	vmovupd	%ymm2, (%r12,%rax,8)
	addq	$4, %rax
	jmp	.Lj_vec4
.Lj_scalar:
	cmpq	%rsi, %rax
	jge	.Lj_done
	vmovsd	(%r15,%rax,8), %xmm2
	vmulsd	%xmm1, %xmm2, %xmm2
	vaddsd	(%r12,%rax,8), %xmm2, %xmm2
	vmovsd	%xmm2, (%r12,%rax,8)
	incq	%rax
	jmp	.Lj_scalar
.Lj_done:
	incq	%r11
	jmp	.Lk_loop
.Lk_done:
	incq	%r10
	jmp	.Li_loop

.Ldone:
	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	ret

	.size	gemm, .-gemm
	.section	.note.GNU-stack,"",@progbits
