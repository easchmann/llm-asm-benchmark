	.globl	gesummv
	.p2align	4, 0x90

# void gesummv(long n, double alpha, double beta, const double *A, const double *B,
#              double *tmp, const double *x, double *y)
# System V AMD64: rdi=n, xmm0=alpha, xmm1=beta, rsi=A, rdx=B, rcx=tmp, r8=x, r9=y

gesummv:
	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	# Save all pointer/register arguments
	movq	%rdi, %r15        # r15 = n
	movq	%rsi, %r10        # r10 = A
	movq	%rdx, %r11        # r11 = B
	movq	%rcx, %r12        # r12 = tmp
	movq	%r8,  %r13        # r13 = x
	movq	%r9,  %r14        # r14 = y

	# Preserve alpha & beta in XMM registers untouched by inner loop
	vmovapd	%xmm0, %xmm15     # xmm15 = alpha
	vmovapd	%xmm1, %xmm14     # xmm14 = beta

	# Broadcast alpha/beta for vectorized combine (not strictly needed)
	# Set up AVX-256 constants
	vbroadcastsd %xmm15, %ymm8    # ymm8 = [a, a, a, a]
	vbroadcastsd %xmm14, %ymm9    # ymm9 = [b, b, b, b]

	xorq	%rbx, %rbx        # rbx = i = 0

.Lrow_loop:
	cmpq	%r15, %rbx
	jge	.Ldone

	movq	%rbx, %rax
	imulq	%r15, %rax        # rax = i * n

	vxorpd	%xmm0, %xmm0, %xmm0    # acc_tmp = 0
	vxorpd	%xmm1, %xmm1, %xmm1    # acc_y   = 0

	xorq	%rcx, %rcx        # rcx = j = 0

	# Vector inner loop: process 4 doubles at a time
	movq	%r15, %rdx
	subq	%rcx, %rdx
	andq	$-4, %rdx         # rdx = (n / 4) * 4  (multiple of 4)
	jz	.Lscalar

.Lvec:
	movq	%rax, %rbp
	addq	%rcx, %rbp
	leaq	(%rbp, %rbp), %rbp   # byte offset into A/B: (i*n+j)*2

	movq	%r13, %r8
	leaq	(%r8, %rcx, 8), %r8  # r8 = &x[j]

	vmovupd	(%r10, %rbp), %ymm4          # 4 doubles of A row
	vmovupd	(%r11, %rbp), %ymm5          # 4 doubles of B row
	vmovupd	(%r8), %ymm6                 # 4 doubles of x

	vmulpd	%ymm6, %ymm4, %ymm7
	vaddpd	%ymm7, %ymm0, %ymm0
	vmulpd	%ymm6, %ymm5, %ymm7
	vaddpd	%ymm7, %ymm1, %ymm1

	addq	$4, %rcx
	cmpq	%rdx, %rcx
	jl	.Lvec

.Lvec_done:
	# Horizontal reduce ymm0 and ymm1
	vextractf128 $1, %ymm0, %xmm4
	vaddpd	%xmm4, %xmm0, %xmm0
	vhaddpd	%xmm0, %xmm0, %xmm0   # xmm0[0] = sum

	vextractf128 $1, %ymm1, %xmm4
	vaddpd	%xmm4, %xmm1, %xmm1
	vhaddpd	%xmm1, %xmm1, %xmm1   # xmm1[0] = sum

.Lscalar:
	cmpq	%r15, %rcx
	jge	.Lrow_fin

	movq	%rax, %rbp
	addq	%rcx, %rbp
	leaq	(%rbp, %rbp), %rbp

	vmovsd	(%r10, %rbp), %xmm4
	vmovsd	(%r11, %rbp), %xmm5
	vmovsd	(%r13, %rcx, 8), %xmm6

	vmulsd	%xmm6, %xmm4, %xmm7
	vaddsd	%xmm7, %xmm0, %xmm0
	vmulsd	%xmm6, %xmm5, %xmm7
	vaddsd	%xmm7, %xmm1, %xmm1

	incq	%rcx
	jmp	.Lscalar

.Lrow_fin:
	vmovsd	%xmm0, (%r12, %rbx, 8)      # tmp[i] = acc_tmp

	vmulsd	%xmm15, %xmm0, %xmm0        # alpha * tmp[i]
	vmulsd	%xmm14, %xmm1, %xmm1        # beta * sum_B
	vaddsd	%xmm0, %xmm1, %xmm1

	vmovsd	%xmm1, (%r14, %rbx, 8)      # y[i] = alpha*tmp[i] + beta*acc_y

	incq	%rbx
	jmp	.Lrow_loop

.Ldone:
	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret
