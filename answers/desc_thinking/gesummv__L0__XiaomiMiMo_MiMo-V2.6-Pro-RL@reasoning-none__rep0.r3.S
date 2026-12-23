	.globl	gesummv
	.p2align	4, 0x90

# void gesummv(long n, double alpha, double beta,
#              const double *A, const double *B,
#              double *tmp, const double *x, double *y)
# rdi=n, xmm0=alpha, xmm1=beta, rsi=A, rdx=B, rcx=tmp, r8=x, r9=y

gesummv:
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	%rdi, %r15        # r15 = n
	movq	%rsi, %r10        # r10 = A
	movq	%rdx, %r11        # r11 = B
	movq	%rcx, %r12        # r12 = tmp
	movq	%r8,  %r13        # r13 = x
	movq	%r9,  %r14        # r14 = y

	vmovapd	%xmm0, %xmm15     # xmm15 = alpha
	vmovapd	%xmm1, %xmm14     # xmm14 = beta

	xorq	%rbx, %rbx        # rbx = i = 0

	# Vector width (4 doubles). Precompute (n & ~3) as vector endpoint.
	movq	%r15, %rax
	shrq	$2, %rax
	shlq	$2, %rax          # rax = n & ~3
	movq	%rax, %r8         # r8 = n & ~3   (vector loop endpoint)

.Lrow_loop:
	cmpq	%r15, %rbx
	jge	.Ldone

	vxorpd	%xmm0, %xmm0, %xmm0   # acc_tmp
	vxorpd	%xmm1, %xmm1, %xmm1   # acc_y

	xorq	%rcx, %rcx        # j = 0

	# row byte offset: (i * n) * 8
	movq	%rbx, %rsi
	imulq	%r15, %rsi        # rsi = i*n (element)
	salq	$3, %rsi          # rsi = byte offset of row start

	testq	%r8, %r8
	jz	.Lscalar

.Lvec:
	# byte offset for A[i][j] and B[i][j]: rsi + j*8
	leaq	(%rsi, %rcx, 8), %rdx
	leaq	(%r13, %rcx, 8), %r9

	vmovupd	(%r10, %rdx), %ymm2
	vmovupd	(%r11, %rdx), %ymm3
	vmovupd	(%r9),         %ymm4

	vmulpd	%ymm4, %ymm2, %ymm5
	vaddpd	%ymm5, %ymm0, %ymm0
	vmulpd	%ymm4, %ymm3, %ymm5
	vaddpd	%ymm5, %ymm1, %ymm1

	addq	$4, %rcx
	cmpq	%r8, %rcx
	jl	.Lvec

	# Reduce ymm0/ymm1 into xmm0/xmm1 using stack
	subq	$64, %rsp
	vmovupd	%ymm0, 0(%rsp)
	vmovupd	%ymm1, 32(%rsp)

	vmovsd	0(%rsp),  %xmm2
	vaddsd	8(%rsp),  %xmm2, %xmm2
	vaddsd	16(%rsp), %xmm2, %xmm2
	vaddsd	24(%rsp), %xmm2, %xmm2
	# xmm2 = scalar sum from vector loop (A*x portion)

	vmovsd	32(%rsp), %xmm3
	vaddsd	40(%rsp), %xmm3, %xmm3
	vaddsd	48(%rsp), %xmm3, %xmm3
	vaddsd	56(%rsp), %xmm3, %xmm3
	# xmm3 = scalar sum from vector loop (B*x portion)

	addq	$64, %rsp

	# Move into xmm0 and xmm1 (overwrite accumulators)
	vmovapd	%xmm2, %xmm0
	vmovapd	%xmm3, %xmm1

.Lscalar:
	cmpq	%r15, %rcx
	jge	.Lrow_fin

	leaq	(%rsi, %rcx, 8), %rdx

	vmovsd	(%r10, %rdx), %xmm2
	vmovsd	(%r11, %rdx), %xmm3
	vmovsd	(%r13, %rcx, 8), %xmm4

	vmulsd	%xmm4, %xmm2, %xmm5
	vaddsd	%xmm5, %xmm0, %xmm0
	vmulsd	%xmm4, %xmm3, %xmm5
	vaddsd	%xmm5, %xmm1, %xmm1

	incq	%rcx
	jmp	.Lscalar

.Lrow_fin:
	vmovsd	%xmm0, (%r12, %rbx, 8)    # tmp[i] = acc_tmp

	vmulsd	%xmm15, %xmm0, %xmm0      # alpha * tmp[i]
	vmulsd	%xmm14, %xmm1, %xmm1      # beta * acc_y
	vaddsd	%xmm0, %xmm1, %xmm1

	vmovsd	%xmm1, (%r14, %rbx, 8)    # y[i]

	incq	%rbx
	jmp	.Lrow_loop

.Ldone:
	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret
