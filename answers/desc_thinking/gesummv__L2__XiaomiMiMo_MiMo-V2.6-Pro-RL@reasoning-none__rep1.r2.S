	.text
	.globl gesummv
	.type gesummv, @function

# SysV ABI:
#   rdi = n
#   xmm0 = alpha
#   xmm1 = beta
#   rsi = A
#   rdx = B
#   rcx = tmp
#   r8  = x
#   r9  = y

gesummv:
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	vbroadcastsd	%xmm0, %ymm10       # ymm10 = alpha
	vbroadcastsd	%xmm1, %ymm11       # ymm11 = beta

	movq	%rdi, %r12          # r12 = n
	movq	%rsi, %r13          # r13 = A
	movq	%rdx, %r14          # r14 = B
	movq	%rcx, %r15          # r15 = tmp
	movq	%r8,  %rbx          # rbx = x
	movq	%r9,  %rbp          # rbp = y

	xorq	%rdi, %rdi          # i = 0

.Lrow_loop:
	cmpq	%r12, %rdi
	jge	.Ldone

	movq	%rdi, %rsi
	imulq	%r12, %rsi
	leaq	(%r13, %rsi, 8), %rax  # &A[i][0]
	leaq	(%r14, %rsi, 8), %rcx  # &B[i][0]

	vxorpd	%ymm2, %ymm2, %ymm2   # acc_A
	vxorpd	%ymm3, %ymm3, %ymm3   # acc_B

	xorq	%r8, %r8            # j = 0

	movq	%r12, %rsi
	subq	%r8, %rsi
	cmpq	$4, %rsi
	jl	.Lscalar_loop

.Lvec_loop:
	vmovupd	(%rax, %r8, 8), %ymm0
	vmovupd	(%rcx, %r8, 8), %ymm1
	vmovupd	(%rbx, %r8, 8), %ymm4

	vmulpd	%ymm4, %ymm0, %ymm0
	vaddpd	%ymm0, %ymm2, %ymm2

	vmulpd	%ymm4, %ymm1, %ymm1
	vaddpd	%ymm1, %ymm3, %ymm3

	addq	$4, %r8

	movq	%r12, %rsi
	subq	%r8, %rsi
	cmpq	$4, %rsi
	jge	.Lvec_loop

.Lscalar_loop:
	movq	%r12, %rsi
	subq	%r8, %rsi
	jz	.Lrow_end

	vmovsd	(%rax, %r8, 8), %xmm0
	vmovsd	(%rcx, %r8, 8), %xmm1
	vmovsd	(%rbx, %r8, 8), %xmm4

	vmulsd	%xmm4, %xmm0, %xmm0
	vaddsd	%xmm0, %xmm2, %xmm2
	vmulsd	%xmm4, %xmm1, %xmm1
	vaddsd	%xmm1, %xmm3, %xmm3

	incq	%r8
	jmp	.Lscalar_loop

.Lrow_end:
	vextractf128	$1, %ymm2, %xmm4
	vaddpd	%xmm2, %xmm4, %xmm2
	vhaddpd	%xmm2, %xmm2, %xmm2

	vextractf128	$1, %ymm3, %xmm4
	vaddpd	%xmm3, %xmm4, %xmm3
	vhaddpd	%xmm3, %xmm3, %xmm3

	vmovsd	%xmm2, (%r15, %rdi, 8)  # tmp[i] = acc_A (scratch)

	vextractf128	$0, %ymm10, %xmm5   # [alpha, alpha]
	vextractf128	$0, %ymm11, %xmm6   # [beta,  beta ]

	vmulsd	%xmm5, %xmm2, %xmm0
	vmulsd	%xmm6, %xmm3, %xmm1
	vaddsd	%xmm0, %xmm1, %xmm0

	vmovsd	%xmm0, (%rbp, %rdi, 8)  # y[i]

	incq	%rdi
	jmp	.Lrow_loop

.Ldone:
	vzeroupper

	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret

	.size gesummv, .-gesummv
