	.text
	.globl gemm
	.type gemm, @function

# void gemm(long ni, long nj, long nk, double alpha, double beta,
#           double *C, const double *A, const double *B)
#
# SysV AMD64 ABI incoming state:
#   %rdi = ni   %rsi = nj   %rdx = nk
#   %xmm0 = alpha  %xmm1 = beta
#   %rcx = C  %r8 = A  %r9 = B      (all row-major)

gemm:
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	%rsi, %r12		# r12 = nj
	movq	%rdx, %r13		# r13 = nk
	movq	%rcx, %r14		# r14 = &C[i][0], walks rows of C
	movq	%r8,  %r15		# r15 = &A[i][0], walks rows of A
	movq	%r9,  %rbp		# rbp = &B[0][0], constant

	# r10 = 8*(nj & ~3) : byte offset where the tail block starts
	movq	%r12, %r10
	andq	$-4, %r10
	leaq	(,%r10,8), %r10
	# r11 = 8*nj - 8    : byte offset of the last element of a row
	movq	%r12, %r11
	shlq	$3, %r11
	subq	$8, %r11

	# ymm8 = [beta, beta, beta, beta];  xmm8 = [beta, beta]
	vmovddup	%xmm1, %xmm8
	vinsertf128	$1, %xmm8, %ymm8, %ymm8

	# %rdi = number of rows still to process (ni >= 1)
.Lrow:
	# ----------------------------------------------------------
	# Phase 1:  C[i][j] <- beta * C[i][j]   (one rounding)
	# ----------------------------------------------------------
	xorq	%rsi, %rsi
	testq	%r10, %r10
	jz	.Lp1_tail
.Lp1_vec:
	vmovupd	(%r14,%rsi), %ymm7
	vmulpd	%ymm8, %ymm7, %ymm7
	vmovupd	%ymm7, (%r14,%rsi)
	addq	$32, %rsi
	cmpq	%r10, %rsi
	jb	.Lp1_vec

.Lp1_tail:
	testb	$2, %r12b		# (nj & 3) >= 2 ?
	jz	.Lp1_scalar
	vmovupd	(%r14,%r10), %xmm7
	vmulpd	%xmm8, %xmm7, %xmm7
	vmovupd	%xmm7, (%r14,%r10)
.Lp1_scalar:
	testb	$1, %r12b		# (nj & 3) odd ?
	jz	.Lp2_init
	vmovsd	(%r14,%r11), %xmm7
	vmulsd	%xmm1, %xmm7, %xmm7
	vmovsd	%xmm7, (%r14,%r11)

	# ----------------------------------------------------------
	# Phase 2:  for k = 0 .. nk-1:
	#   t = alpha * A[i][k]
	#   C[i][j] <- C[i][j] + t * B[k][j]
	# ----------------------------------------------------------
.Lp2_init:
	movq	%r15, %rax		# &A[i][k], starts at k = 0
	movq	%rbp, %r8		# &B[k][0], starts at k = 0
	movq	%r13, %rdx		# k-loop counter (nk >= 1)

.Lkloop:
	# t = alpha * A[i][k]  (scalar, one rounding)
	vmovsd	(%rax), %xmm2
	vmulsd	%xmm0, %xmm2, %xmm2
	# broadcast t:  ymm5 = [t,t,t,t], xmm5 = [t,t]
	vmovddup	%xmm2, %xmm5
	vinsertf128	$1, %xmm5, %ymm5, %ymm5

	xorq	%rsi, %rsi
	testq	%r10, %r10
	jz	.Lp2_tail
.Lp2_vec:
	vmovupd	(%r8,%rsi), %ymm6
	vmulpd	%ymm5, %ymm6, %ymm6	# t * B[k][j..j+3]
	vmovupd	(%r14,%rsi), %ymm7
	vaddpd	%ymm6, %ymm7, %ymm7	# C + (t*B)   -- not fused
	vmovupd	%ymm7, (%r14,%rsi)
	addq	$32, %rsi
	cmpq	%r10, %rsi
	jb	.Lp2_vec

.Lp2_tail:
	testb	$2, %r12b
	jz	.Lp2_scalar
	vmovupd	(%r8,%r10), %xmm6
	vmulpd	%xmm5, %xmm6, %xmm6
	vmovupd	(%r14,%r10), %xmm7
	vaddpd	%xmm6, %xmm7, %xmm7
	vmovupd	%xmm7, (%r14,%r10)
.Lp2_scalar:
	testb	$1, %r12b
	jz	.Lknext
	vmovsd	(%r8,%r11), %xmm6
	vmulsd	%xmm2, %xmm6, %xmm6
	vmovsd	(%r14,%r11), %xmm7
	vaddsd	%xmm6, %xmm7, %xmm7
	vmovsd	%xmm7, (%r14,%r11)

.Lknext:
	addq	$8, %rax		# next element of row A[i][*]
	leaq	(%r8,%r12,8), %r8	# next row of B
	decq	%rdx
	jnz	.Lkloop

	# next row of C and of A
	leaq	(%r14,%r12,8), %r14
	leaq	(%r15,%r13,8), %r15
	decq	%rdi
	jnz	.Lrow

	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	ret

	.size gemm, .-gemm
	.section .note.GNU-stack,"",@progbits
