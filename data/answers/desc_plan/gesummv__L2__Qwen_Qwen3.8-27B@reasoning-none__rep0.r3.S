	.text
	.globl gesummv
	.type gesummv, @function

gesummv:
	# Prologue
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	pushq	%rbx
	pushq	%r11
	subq	$32, %rsp

	# Save YMM6 and YMM7 (callee-saved)
	vmovapd	%xmm6, 0(%rsp)
	vmovapd	%xmm7, 16(%rsp)

	# Load arguments
	# System V AMD64 ABI:
	# %rdi = n
	# %xmm0 = alpha
	# %xmm1 = beta
	# %rcx = A
	# %r8 = B
	# %r9 = tmp
	# Stack: x is at 16(%rbp) after push of rbp
	#        y is at 24(%rbp) after push of rbp
	movq	%rdi, %r12          # n
	movq	%rcx, %r13          # A
	movq	%r8, %r14           # B
	movq	%r9, %rsi           # tmp
	movq	16(%rbp), %r15       # x
	movq	24(%rbp), %rbx       # y

	# Compute row stride (n * 8)
	movq	%r12, %rax
	shlq	$3, %rax
	movq	%rax, %r11

	movq	$0, %rcx             # outer loop index

.Louter_loop:
	vxorps	%xmm2, %xmm2, %xmm2  # acc_A = 0
	vxorps	%xmm3, %xmm3, %xmm3  # acc_B = 0

	movq	%r13, %r8            # ptr_A
	movq	%r14, %r9            # ptr_B
	movq	%r15, %rax           # ptr_x

	cmpq	$8, %r12
	jl	.Ltail_only

	# Vector main loop
	movq	%r12, %rdx
	shrq	$3, %rdx             # rdx = n / 8

.Lvec_inner:
	vmovupd	(%r8), %ymm4
	vmovupd	(%r9), %ymm5
	vmovupd	(%rax), %ymm6

	vmulpd	%ymm4, %ymm6, %ymm7
	vaddpd	%ymm7, %ymm2, %ymm2

	vmulpd	%ymm5, %ymm6, %ymm7
	vaddpd	%ymm7, %ymm3, %ymm3

	addq	$64, %r8
	addq	$64, %r9
	addq	$64, %rax
	decq	%rdx
	jnz	.Lvec_inner

	# Scalar tail loop
	movq	%r12, %rdx
	andq	$7, %rdx

.Ltail_inner:
	jz	.Lreduce

	movsd	(%r8), %xmm4
	movsd	(%r9), %xmm5
	movsd	(%rax), %xmm6

	vmulsd	%xmm4, %xmm6, %xmm7
	vaddsd	%xmm7, %xmm2, %xmm2

	vmulsd	%xmm5, %xmm6, %xmm7
	vaddsd	%xmm7, %xmm3, %xmm3

	addq	$8, %r8
	addq	$8, %r9
	addq	$8, %rax
	decq	%rdx
	jnz	.Ltail_inner

.Lreduce:
	# Reduce acc_A (%ymm2) to scalar
	vextractf128 $1, %ymm2, %xmm4
	vaddpd	%xmm2, %xmm4, %xmm4
	vpermilpd	$0x08, %xmm4, %xmm5
	vaddpd	%xmm4, %xmm5, %xmm4
	vpermilpd	$0x08, %xmm4, %xmm5
	vaddpd	%xmm4, %xmm5, %xmm4
	vmovapd	%xmm4, %xmm2

	# Reduce acc_B (%ymm3) to scalar
	vextractf128 $1, %ymm3, %xmm4
	vaddpd	%xmm3, %xmm4, %xmm4
	vpermilpd	$0x08, %xmm4, %xmm5
	vaddpd	%xmm4, %xmm5, %xmm4
	vpermilpd	$0x08, %xmm4, %xmm5
	vaddpd	%xmm4, %xmm5, %xmm4
	vmovapd	%xmm4, %xmm3

	# y[i] = alpha * acc_A + beta * acc_B
	vmulsd	%xmm0, %xmm2, %xmm4
	vmulsd	%xmm1, %xmm3, %xmm5
	vaddsd	%xmm4, %xmm5, %xmm4

	movsd	%xmm2, (%rsi)      # tmp[i] = acc_A
	movsd	%xmm4, (%rbx)      # y[i] = result

	# Advance pointers
	addq	%r11, %r13
	addq	%r11, %r14
	addq	$8, %rsi
	addq	$8, %rbx

	incq	%rcx
	cmpq	%r12, %rcx
	jl	.Louter_loop

.Lend:
	# Restore YMM6 and YMM7
	vmovapd	0(%rsp), %xmm6
	vmovapd	16(%rsp), %xmm7
	addq	$32, %rsp
	popq	%r11
	popq	%rbx
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	ret

.Ltail_only:
	movq	%r12, %rdx
	jmp	.Ltail_inner

	.size gesummv, .-gesummv
