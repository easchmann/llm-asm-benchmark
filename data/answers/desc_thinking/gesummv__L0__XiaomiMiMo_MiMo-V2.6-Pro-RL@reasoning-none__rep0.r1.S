	.globl	gesummv
	.p2align	4, 0x90

# void gesummv(long n, double alpha, double beta, const double *A, const double *B,
#              double *tmp, const double *x, double *y)
# SysV: rdi=n, xmm0=alpha, xmm1=beta, rsi=A, rdx=B, rcx=tmp, r8=x, r9=y

gesummv:
	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	%rsi, %r10
	movq	%rdx, %r11
	movq	%rcx, %r12
	movq	%r8,  %r13
	movq	%r9,  %r14

	movq	%rdi, %rsi

	vunpcklpd %xmm0, %xmm0, %xmm0
	vunpcklpd %xmm1, %xmm1, %xmm1
	vinsertf128 $1, %xmm0, %ymm0, %ymm8
	vinsertf128 $1, %xmm1, %ymm9, %ymm9

	movl	$0, %r15d

.Lrow_loop:
	cmpq	%rsi, %r15
	jge	.Ldone

	movq	%r15, %rax
	imulq	%rsi, %rax

	xorpd	%xmm6, %xmm6
	xorpd	%xmm7, %xmm7

	movq	$0, %rbp

.Lcol_vec:
	movq	%rsi, %rbx
	subq	%rbp, %rbx
	cmpq	$4, %rbx
	jl	.Lcol_vec_done

	leaq	(%rax, %rbp), %rdi
	leaq	(%rdi, %rdi, 1), %rdi

	movq	%r13, %rcx
	shlq	$3, %rbp
	addq	%rbp, %rcx
	shrq	$3, %rbp

	vmovupd	(%r10, %rdi), %ymm0
	vmovupd	(%r11, %rdi), %ymm1
	vmovupd	(%rcx), %ymm2

	vmulpd	%ymm2, %ymm0, %ymm3
	vaddpd	%ymm3, %ymm6, %ymm6
	vmulpd	%ymm2, %ymm1, %ymm3
	vaddpd	%ymm3, %ymm7, %ymm7

	addq	$4, %rbp
	jmp	.Lcol_vec

.Lcol_vec_done:
	vextractf128	$1, %ymm6, %xmm4
	addpd	%xmm4, %xmm6
	vhaddpd	%xmm6, %xmm6, %xmm6

	vextractf128	$1, %ymm7, %xmm4
	addpd	%xmm4, %xmm7
	vhaddpd	%xmm7, %xmm7, %xmm7

.Lcol_scalar:
	cmpq	%rsi, %rbp
	jge	.Lrow_fin

	leaq	(%rax, %rbp), %rdi
	vmovsd	(%r10, %rdi, 8), %xmm0
	vmovsd	(%r11, %rdi, 8), %xmm1
	vmovsd	(%r13, %rbp, 8), %xmm2

	vmulsd	%xmm2, %xmm0, %xmm3
	vaddsd	%xmm3, %xmm6, %xmm6
	vmulsd	%xmm2, %xmm1, %xmm3
	vaddsd	%xmm3, %xmm7, %xmm7

	incq	%rbp
	jmp	.Lcol_scalar

.Lrow_fin:
	movsd	%xmm6, (%r12, %r15, 8)

	vmulsd	%xmm8, %xmm6, %xmm6
	vmulsd	%xmm9, %xmm7, %xmm7
	vaddsd	%xmm6, %xmm7, %xmm7

	movsd	%xmm7, (%r14, %r15, 8)

	incq	%r15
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
