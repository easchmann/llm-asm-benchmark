	.text
	.globl mm2
	.type mm2, @function
	.p2align 4

# void mm2(long ni, long nj, long nk, long nl,
#          double alpha, double beta,
#          double *tmp, const double *A, const double *B, const double *C, double *D)
#
# System V calling convention:
#   %rdi = ni
#   %rsi = nj
#   %rdx = nk
#   %rcx = nl
#   %xmm0 = alpha
#   %xmm1 = beta
#   %r8  = tmp
#   %r9  = A
#   [rsp+8]  = B  (7th arg)
#   [rsp+16] = C  (8th arg)
#   [rsp+24] = D  (9th arg)

mm2:
	pushq	%rbp
	movq	%rsp, %rbp
	# Extract stack args
	movq	8(%rbp),	%r12		# B
	movq	16(%rbp),	%r13		# C
	movq	24(%rbp),	%r14		# D
	subq	$16, %rsp			# align to 16 bytes
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	pushq	%r10
	pushq	%r11

	# Save arguments to stack slots
	# Offsets from %rbp:
	#   -8: B, -16: C, -24: D, -32: tmp, -40: A
	#   -48: alpha, -56: beta
	#   -64: ni, -72: nj, -80: nk, -88: nl
	movq	%r12, -8(%rbp)
	movq	%r13, -16(%rbp)
	movq	%r14, -24(%rbp)
	movq	%r8,  -32(%rbp)
	movq	%r9,  -40(%rbp)
	movsd	%xmm0, -48(%rbp)
	movsd	%xmm1, -56(%rbp)
	movq	%rdi, -64(%rbp)
	movq	%rsi, -72(%rbp)
	movq	%rdx, -80(%rbp)
	movq	%rcx, -88(%rbp)

	# Load working registers
	# %r10=ni, %r11=nj, %r12=nk, %r13=nl
	# %r14=B, %r15=C, %rbx=D, %r8=tmp, %r9=A
	# %xmm0=alpha, %xmm1=beta
	movq	-64(%rbp), %r10
	movq	-72(%rbp), %r11
	movq	-80(%rbp), %r12
	movq	-88(%rbp), %r13
	movq	-8(%rbp),  %r14
	movq	-16(%rbp), %r15
	movq	-24(%rbp), %rbx
	movq	-32(%rbp), %r8
	movq	-40(%rbp), %r9
	movsd	-48(%rbp), %xmm0
	movsd	-56(%rbp), %xmm1

	# Early exit if any dimension is 0
	cmpq	$0, %r10
	je	.Lmm2_done
	cmpq	$0, %r11
	je	.Lmm2_done
	cmpq	$0, %r12
	je	.Lmm2_done
	cmpq	$0, %r13
	je	.Lmm2_done

	# =========================================================================
	# Phase 1: tmp[i][j] = alpha * sum_k A[i][k] * B[k][j]
	# A is ni x nk, B is nk x nj, tmp is ni x nj (all row-major)
	# =========================================================================
	xorq	%rax, %rax			# i = 0
.Lp1_i:
	cmpq	%r10, %rax
	jge	.Lp1_i_done

	# Precompute A row pointer: A + i*nk
	movq	%rax, %rdx
	imulq	%r12, %rdx			# rdx = i * nk
	leaq	(%r9, %rdx, 8), %rdx		# rdx = &A[i*nk]
	movq	%rdx, -96(%rbp)		# save A_row_base

	# Precompute tmp row pointer: tmp + i*nj
	movq	%rax, %rdx
	imulq	%r11, %rdx			# rdx = i * nj
	leaq	(%r8, %rdx, 8), %rdx		# rdx = &tmp[i*nj]
	movq	%rdx, -104(%rbp)		# save tmp_row_base

	# j loop
	xorq	%rsi, %rsi			# j = 0
.Lp1_j:
	cmpq	%r11, %rsi
	jge	.Lp1_j_done

	# sum = 0
	xorpd	%xmm2, %xmm2		# sum = 0

	# k loop
	xorq	%rcx, %rcx			# k = 0
.Lp1_k:
	cmpq	%r12, %rcx
	jge	.Lp1_k_done

	# Load A[i*nk + k]
	movq	-96(%rbp), %rdx
	leaq	(%rdx, %rcx, 8), %rdx
	movsd	(%rdx), %xmm3		# xmm3 = A[i*nk+k]

	# Load B[k*nj + j]
	movq	%rcx, %rdx
	imulq	%r11, %rdx			# rdx = k * nj
	addq	%rsi, %rdx			# rdx = k * nj + j
	leaq	(%r14, %rdx, 8), %rdx
	movsd	(%rdx), %xmm4		# xmm4 = B[k*nj+j]

	mulsd	%xmm4, %xmm3		# xmm3 = A * B
	addsd	%xmm3, %xmm2		# sum += A * B

	incl	%rcx
	jmp	.Lp1_k

.Lp1_k_done:
	# tmp[i*nj + j] = alpha * sum
	movsd	-48(%rbp), %xmm3		# xmm3 = alpha
	mulsd	%xmm3, %xmm2		# xmm2 = alpha * sum

	# Store to tmp[i*nj + j]
	movq	-104(%rbp), %rdx
	leaq	(%rdx, %rsi, 8), %rdx
	movsd	%xmm2, (%rdx)

	incl	%rsi
	jmp	.Lp1_j

.Lp1_j_done:
	incl	%rax
	jmp	.Lp1_i

.Lp1_i_done:
	# =========================================================================
	# Phase 2: D[i][j] = beta * D[i][j] + sum_k tmp[i][k] * C[k][j]
	# D is ni x nl, tmp is ni x nj, C is nj x nl
	# =========================================================================
	xorq	%rax, %rax			# i = 0
.Lp2_i:
	cmpq	%r10, %rax
	jge	.Lp2_i_done

	# Precompute tmp row pointer: tmp + i*nj
	movq	%rax, %rdx
	imulq	%r11, %rdx			# rdx = i * nj
	leaq	(%r8, %rdx, 8), %rdx		# rdx = &tmp[i*nj]
	movq	%rdx, -112(%rbp)		# save tmp_row_base

	# Precompute D row pointer: D + i*nl
	movq	%rax, %rdx
	imulq	%r13, %rdx			# rdx = i * nl
	leaq	(%rbx, %rdx, 8), %rdx		# rdx = &D[i*nl]
	movq	%rdx, -120(%rbp)		# save D_row_base

	# j loop (over nl columns)
	xorq	%rsi, %rsi			# j = 0
.Lp2_j:
	cmpq	%r13, %rsi
	jge	.Lp2_j_done

	# sum = 0
	xorpd	%xmm2, %xmm2		# sum = 0

	# k loop (over nj)
	xorq	%rcx, %rcx			# k = 0
.Lp2_k:
	cmpq	%r11, %rcx
	jge	.Lp2_k_done

	# Load tmp[i*nj + k]
	movq	-112(%rbp), %rdx
	leaq	(%rdx, %rcx, 8), %rdx
	movsd	(%rdx), %xmm3		# xmm3 = tmp[i*nj+k]

	# Load C[k*nl + j]
	movq	%rcx, %rdx
	imulq	%r13, %rdx			# rdx = k * nl
	addq	%rsi, %rdx			# rdx = k * nl + j
	leaq	(%r15, %rdx, 8), %rdx
	movsd	(%rdx), %xmm4		# xmm4 = C[k*nl+j]

	mulsd	%xmm4, %xmm3		# xmm3 = tmp * C
	addsd	%xmm3, %xmm2		# sum += tmp * C

	incl	%rcx
	jmp	.Lp2_k

.Lp2_k_done:
	# Load current D[i*nl+j]
	movq	-120(%rbp), %rdx
	leaq	(%rdx, %rsi, 8), %rdx
	movsd	(%rdx), %xmm3		# xmm3 = D[i*nl+j]

	# D[i*nl+j] = beta * D[i*nl+j] + sum
	movsd	-56(%rbp), %xmm4		# xmm4 = beta
	mulsd	%xmm4, %xmm3		# xmm3 = beta * D[i*nl+j]
	addsd	%xmm2, %xmm3		# xmm3 = beta*D + sum
	movsd	%xmm3, (%rdx)		# store back to D

	incl	%rsi
	jmp	.Lp2_j

.Lp2_j_done:
	incl	%rax
	jmp	.Lp2_i

.Lp2_i_done:

.Lmm2_done:
	# Epilogue
	addq	$16, %rsp			# undo the subq $16
	popq	%r11
	popq	%r10
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

	.size mm2, .-mm2
	.section .note.GNU-stack,"",@progbits
