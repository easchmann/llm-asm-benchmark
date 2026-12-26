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
	# Save callee-saved registers we use
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	# Move scalar alpha/beta aside so we can broadcast them into ymm
	# but keep the originals accessible. We'll just keep xmm0/xmm1 too —
	# they aren't clobbered by our vmulpd/vaddpd which use other regs.
	# Actually simpler: broadcast into ymm and ALSO keep the scalar in xmm0/xmm1.
	# But our inner loop uses ymm0/ymm1 for loads; so we should avoid clobbering
	# the scalar alpha/beta in ymm0/ymm1. Put broadcasts into ymm10/ymm11.

	# We need scalar alpha/beta later for y[i] computation. xmm0/xmm1 are the original.
	# In the row_end we use vmulsd with xmm10/xmm11 lanes. Let's just use ymm10/ymm11
	# broadcasts and extract lane 0 each iteration — this is fine and avoids stack usage.

	vbroadcastsd	%xmm0, %ymm10       # ymm10 = alpha in all lanes
	vbroadcastsd	%xmm1, %ymm11       # ymm11 = beta  in all lanes

	movq	%rdi, %r12          # r12 = n
	movq	%rsi, %r13          # r13 = A
	movq	%rdx, %r14          # r14 = B
	movq	%rcx, %r15          # r15 = tmp
	movq	%r8,  %rbx          # rbx = x
	# y is still in r9
	movq	%r9,  %rbp          # rbp = y

	xorq	%rdi, %rdi          # i = 0

.Lrow_loop:
	cmpq	%r12, %rdi
	jge	.Ldone

	# Compute byte offset = i*n*8 for row i
	movq	%rdi, %rsi
	imulq	%r12, %rsi
	leaq	(%r13, %rsi, 8), %rax  # rax = &A[i][0]
	leaq	(%r14, %rsi, 8), %rcx  # rcx = &B[i][0]

	# Zero accumulators
	vxorpd	%ymm2, %ymm2, %ymm2   # acc_A
	vxorpd	%ymm3, %ymm3, %ymm3   # acc_B

	xorq	%r8, %r8            # j = 0

	# Vector loop: 4 elements
	movq	%r12, %rsi
	subq	%r8, %rsi
	cmpq	$4, %rsi
	jl	.Lscalar_loop

.Lvec_loop:
	vmovupd	(%rax, %r8, 8), %ymm0      # A row 4 elems
	vmovupd	(%rcx, %r8, 8), %ymm1      # B row 4 elems
	vmovupd	(%rbx, %r8, 8), %ymm4      # x 4 elems

	vmulpd	%ymm4, %ymm0, %ymm0        # A * x
	vaddpd	%ymm0, %ymm2, %ymm2        # acc_A += A*x

	vmulpd	%ymm4, %ymm1, %ymm1        # B * x
	vaddpd	%ymm1, %ymm3, %ymm3        # acc_B += B*x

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
	# Horizontal sum ymm2 (acc_A) into xmm2[0]
	vextractf128	$1, %ymm2, %xmm4
	vaddpd	%xmm2, %xmm4, %xmm2     # 2 pairs sums
	vhaddpd	%xmm2, %xmm2, %xmm2     # sum both

	# Horizontal sum ymm3 (acc_B) into xmm3[0]
	vextractf128	$1, %ymm3, %xmm4
	vaddpd	%xmm3, %xmm4, %xmm3
	vhaddpd	%xmm3, %xmm3, %xmm3

	# tmp[i] = acc_A (optional scratch, not strictly needed but spec says it may hold it)
	vmovsd	%xmm2, (%r15, %rdi, 8)

	# y[i] = alpha*acc_A + beta*acc_B
	# Use lane 0 of ymm10/ymm11. vextractf128 $0, %ymm10, %xmm5 gives lower 128 (contains lane 0)
	# Actually simpler: vmulsd %xmm10, %xmm2 ... but xmm10 hasn't been set — only ymm10.
	# Use vextractf128. Or since vbroadcastsd #0 sets all lanes and lower 128 is [alpha, alpha],
	# vextractf128 $0 %ymm10, %xmm5 works. Let's use that.

	# Actually even simpler: we can use vpermilpd $0, %xmm10, %xmm5 to put alpha in both lanes
	# of xmm5. But let's just multiply using ymm extracts.

	vextractf128	$0, %ymm10, %xmm5   # [alpha, alpha]
	vextractf128	$0, %ymm11, %xmm6   # [beta,  beta ]

	vmulsd	%xmm5, %xmm2, %xmm0     # alpha * acc_A
	vmulsd	%xmm6, %xmm3, %xmm1     # beta  * acc_B
	vaddsd	%xmm0, %xmm1, %xmm0

	vmovsd	%xmm0, (%rbp, %rdi, 8)  # y[i] = result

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
