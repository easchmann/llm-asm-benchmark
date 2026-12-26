	.text
	.globl gesummv
	.type gesummv, @function

# void gesummv(long n, double alpha, double beta,
#              const double *A, const double *B,
#              double *tmp, const double *x, double *y)
#
# System V AMD64:
#   rdi=n, xmm0=alpha, xmm1=beta, rsi=A, rdx=B, rcx=tmp, r8=x, r9=y
#
# Computes for each row i:
#   sA = sum_j A[i][j] * x[j]
#   sB = sum_j B[i][j] * x[j]
#   tmp[i] = sA
#   y[i]   = alpha * sA + beta * sB

gesummv:
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$40, %rsp               # scratch (n, alpha, beta) + alignment

	movq	%rdi, %r12              # r12 = n
	movq	%rsi, %rax              # rax = A
	movq	%rdx, %r13              # r13 = B
	movq	%rcx, %r14              # r14 = tmp
	movq	%r8,  %rbx              # rbx = x
	movq	%r9,  %r15              # r15 = y

	movsd	%xmm0, -8(%rbp)         # save alpha
	movsd	%xmm1, -16(%rbp)        # save beta

	xorq	%r10, %r10              # r10 = i (row)

.Lrow:
	cmpq	%r12, %r10
	jge	.Ldone

	# row offsets: rowPtr = i*n*8
	movq	%r10, %rdi
	imulq	%r12, %rdi
	leaq	(%rax,%rdi,8), %r8      # r8 = &A[i][0]
	leaq	(%r13,%rdi,8), %r9      # r9 = &B[i][0]

	# accumulators
	vpxor	%xmm2, %xmm2, %xmm2     # sumA vec (4 doubles)
	vpxor	%xmm3, %xmm3, %xmm3     # sumB vec (4 doubles)
	vpxor	%xmm4, %xmm4, %xmm4     # sumA tail
	vpxor	%xmm5, %xmm5, %xmm5     # sumB tail

	xorq	%rcx, %rcx              # rcx = j

.Lcol:
	movq	%r12, %rdx
	subq	%rcx, %rdx              # remaining = n - j
	jz	.Lrow_reduce

	cmpq	$4, %rdx
	jl	.Lscal

	# ---- 4-wide path ----
	vmovupd	(%rbx,%rcx,8), %ymm6        # x[j..j+3]

	vmovupd	(%r8,%rcx,8), %ymm7
	vmulpd	%ymm6, %ymm7, %ymm7
	vaddpd	%ymm7, %ymm2, %ymm2

	vmovupd	(%r9,%rcx,8), %ymm7
	vmulpd	%ymm6, %ymm7, %ymm7
	vaddpd	%ymm7, %ymm3, %ymm3

	addq	$4, %rcx
	jmp	.Lcol

.Lscal:
	# ---- scalar tail ----
	vmovsd	(%rbx,%rcx,8), %xmm6

	vmovsd	(%r8,%rcx,8), %xmm7
	vmulsd	%xmm6, %xmm7, %xmm7
	vaddsd	%xmm7, %xmm4, %xmm4

	vmovsd	(%r9,%rcx,8), %xmm7
	vmulsd	%xmm6, %xmm7, %xmm7
	vaddsd	%xmm7, %xmm5, %xmm5

	incq	%rcx
	jmp	.Lcol

.Lrow_reduce:
	# horizontal reduce ymm2 -> xmm2 (sumA)
	vextractf128	$1, %ymm2, %xmm6
	vaddpd	%xmm6, %xmm2, %xmm2
	vhaddpd	%xmm2, %xmm2, %xmm2
	vaddsd	%xmm4, %xmm2, %xmm2

	# horizontal reduce ymm3 -> xmm3 (sumB)
	vextractf128	$1, %ymm3, %xmm6
	vaddpd	%xmm6, %xmm3, %xmm3
	vhaddpd	%xmm3, %xmm3, %xmm3
	vaddsd	%xmm5, %xmm3, %xmm3

	# tmp[i] = sumA
	vmovsd	%xmm2, (%r14,%r10,8)

	# y[i] = alpha*sumA + beta*sumB
	vmovsd	-8(%rbp), %xmm6
	vmulsd	%xmm6, %xmm2, %xmm2
	vmovsd	-16(%rbp), %xmm6
	vmulsd	%xmm6, %xmm3, %xmm3
	vaddsd	%xmm3, %xmm2, %xmm2
	vmovsd	%xmm2, (%r15,%r10,8)

	incq	%r10
	jmp	.Lrow

.Ldone:
	vzeroupper

	addq	$40, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

	.size gesummv, .-gesummv
