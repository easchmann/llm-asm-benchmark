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

	# spill alpha, beta (16 bytes) + r12..r15 (32 bytes) = 48 bytes;
	# call pushes 8, pushq %rbp pushes another 8 -> total 64 -> 16-aligned
	subq	$48, %rsp

	movsd	%xmm0, -8(%rbp)
	movsd	%xmm1, -16(%rbp)

	movq	%rdx, %r12              # r12 = B (callee-saved)
	movq	%rcx, %r13              # r13 = tmp (callee-saved)
	movq	%r8,  %r14              # r14 = x  (callee-saved)
	movq	%r9,  %r15              # r15 = y  (callee-saved)

	movq	%rdi, %r10              # r10 = n
	movq	%rsi, %r11              # r11 = A

	xorq	%rax, %rax              # rax = i (outer loop)

.Lrow:
	cmpq	%r10, %rax
	jge	.Ldone

	# row offsets: rowIdx = i*n
	movq	%rax, %rdi
	imulq	%r10, %rdi
	leaq	(%r11,%rdi,8), %rsi     # rsi = &A[i][0]
	leaq	(%r12,%rdi,8), %rdx     # rdx = &B[i][0]

	# accumulators
	vpxor	%ymm2, %ymm2, %ymm2     # sumA vec (4 doubles)
	vpxor	%ymm3, %ymm3, %ymm3     # sumB vec (4 doubles)
	vpxor	%xmm4, %xmm4, %xmm4     # sumA tail
	vpxor	%xmm5, %xmm5, %xmm5     # sumB tail

	xorq	%rcx, %rcx              # rcx = j

.Lcol:
	movq	%r10, %r8
	subq	%rcx, %r8               # remaining = n - j
	jz	.Lrow_reduce

	cmpq	$4, %r8
	jl	.Lscal

	# ---- 4-wide path ----
	vmovupd	(%r14,%rcx,8), %ymm6    # x[j..j+3]

	vmovupd	(%rsi,%rcx,8), %ymm7
	vmulpd	%ymm6, %ymm7, %ymm7
	vaddpd	%ymm7, %ymm2, %ymm2

	vmovupd	(%rdx,%rcx,8), %ymm7
	vmulpd	%ymm6, %ymm7, %ymm7
	vaddpd	%ymm7, %ymm3, %ymm3

	addq	$4, %rcx
	jmp	.Lcol

.Lscal:
	# ---- scalar tail ----
	vmovsd	(%r14,%rcx,8), %xmm6

	vmovsd	(%rsi,%rcx,8), %xmm7
	vmulsd	%xmm6, %xmm7, %xmm7
	vaddsd	%xmm7, %xmm4, %xmm4

	vmovsd	(%rdx,%rcx,8), %xmm7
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
	vextractf128	$1, %ymm3, %xmm7
	vaddpd	%xmm7, %xmm3, %xmm3
	vhaddpd	%xmm3, %xmm3, %xmm3
	vaddsd	%xmm5, %xmm3, %xmm3

	# tmp[i] = sumA
	vmovsd	%xmm2, (%r13,%rax,8)

	# y[i] = alpha*sumA + beta*sumB
	vmovsd	-8(%rbp), %xmm6
	vmulsd	%xmm6, %xmm2, %xmm2     # alpha*sumA
	vmovsd	-16(%rbp), %xmm6
	vmulsd	%xmm6, %xmm3, %xmm3     # beta*sumB
	vaddsd	%xmm2, %xmm3, %xmm3
	vmovsd	%xmm3, (%r15,%rax,8)

	incq	%rax
	jmp	.Lrow

.Ldone:
	vzeroupper

	addq	$48, %rsp
	popq	%rbp
	ret

	.size gesummv, .-gesummv
