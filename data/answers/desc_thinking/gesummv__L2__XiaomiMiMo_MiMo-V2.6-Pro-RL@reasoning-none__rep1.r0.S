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
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	# Move pointer args into callee-saved regs so we can reuse rdi/rsi/rdx/rcx
	movq	%rdi, %rbp          # rbp = n
	movq	%rsi, %r12          # r12 = A
	movq	%rdx, %r13          # r13 = B
	movq	%rcx, %r14          # r14 = tmp
	movq	%r8,  %r15          # r15 = x
	movq	%r9,  %rbx          # rbx = y

	# Broadcast alpha and beta
	vbroadcastsd	%xmm0, %ymm10       # ymm10 = alpha * 8
	vbroadcastsd	%xmm1, %ymm11       # ymm11 = beta  * 8

	xorq	%rdi, %rdi          # i = 0

.Lrow_loop:
	# i >= n ?
	cmpq	%rbp, %rdi
	jge	.Ldone

	# Compute:
	#   tmp_i = sum_j A[i,j] * x[j]
	#   y_i   = sum_j B[i,j] * x[j] * beta  -- accumulate here, add alpha*tmp later
	#
	# We accumulate y_i directly with: acc = sum_j B[i,j]*x[j], then
	# y_i = alpha*tmp_i + beta*acc.

	# Pointers to current row of A and B
	# row i of A: r12 + i*n*8
	# row i of B: r13 + i*n*8
	movq	%rdi, %rsi
	imulq	%rbp, %rsi
	movq	%rsi, %rdx
	shlq	$3, %rdx            # rdx = i*n*8 (byte offset)
	leaq	(%r12, %rdx), %rax  # rax = &A[i][0]
	lea    (%r13, %rdx), %rcx  # rcx = &B[i][0]

	# Accumulators for Ai*x and Bi*x
	vxorpd	%ymm2, %ymm2, %ymm2   # acc_A
	vxorpd	%ymm3, %ymm3, %ymm3   # acc_B

	xorq	%r8, %r8            # j = 0

	# Vector loop: process 4 elements at a time
.Lvec_loop:
	movq	%rbp, %rsi
	subq	%r8, %rsi
	cmpq	$4, %rsi
	jl	.Lscalar_loop

	vmovupd	(%rax, %r8, 8), %ymm0      # A row 4 elems
	vmovupd	(%rcx, %r8, 8), %ymm1      # B row 4 elems
	vmovupd	(%r15, %r8, 8), %ymm4      # x 4 elems

	vmulpd	%ymm4, %ymm0, %ymm0        # A * x
	vaddpd	%ymm0, %ymm2, %ymm2        # acc_A += A*x

	vmulpd	%ymm4, %ymm1, %ymm1        # B * x
	vaddpd	%ymm1, %ymm3, %ymm3        # acc_B += B*x

	addq	$4, %r8
	jmp	.Lvec_loop

.Lscalar_loop:
	movq	%rbp, %rsi
	subq	%r8, %rsi
	jz	.Lrow_end

	# Scalar remainder
	vmovsd	(%rax, %r8, 8), %xmm0
	vmovsd	(%rcx, %r8, 8), %xmm1
	vmovsd	(%r15, %r8, 8), %xmm4

	vmulsd	%xmm4, %xmm0, %xmm0
	vaddsd	%xmm0, %xmm2, %xmm2
	vmulsd	%xmm4, %xmm1, %xmm1
	vaddsd	%xmm1, %xmm3, %xmm3

	incq	%r8
	jmp	.Lscalar_loop

.Lrow_end:
	# Horizontal sum ymm2 (acc_A) and ymm3 (acc_B)
	vextractf128	$1, %ymm2, %xmm4
	vaddpd	%xmm2, %xmm4, %xmm2
	vhaddpd	%xmm2, %xmm2, %xmm2     # xmm2[0] = sum of acc_A

	vextractf128	$1, %ymm3, %xmm4
	vaddpd	%xmm3, %xmm4, %xmm3
	vhaddpd	%xmm3, %xmm3, %xmm3     # xmm3[0] = sum of acc_B

	# tmp[i] = acc_A
	vmovsd	%xmm2, (%r14, %rdi, 8)

	# y[i] = alpha * tmp[i] + beta * acc_B
	vmulsd	%xmm0, %xmm2, %xmm0     # xmm0[0] = alpha (unchanged in vector mode? recompute)
	vmulsd	%xmm0, %xmm2, %xmm0     # placeholder, will be overwritten below

	# Recompute properly: alpha is in xmm10's lane 0? We broadcast alpha into all lanes
	# of ymm10, so extract lane 0: use vmovapd to ymm then vextractf128. Simpler: keep
	# alpha and beta in xmm registers as well before broadcasting. Let's just load from a
	# stack copy. But easier: reconstruct from ymm10 lane 0 via vmovapd / vextractf128.

	# Let's fix this: before this point, we stored alpha and beta on stack so we can
	# reload them as scalars. But to avoid stack usage complexity here, note that
	# vextractf128 $0, %ymm10, %xmm10 places lower 128 bits (which has alpha at lane 0)
	# into xmm10.

	# Actually ymm10 was populated by vbroadcastsd so all lanes are alpha. Take lane 0.
	vextractf128	$0, %ymm10, %xmm10  # xmm10 = [alpha, alpha] in low 128
	vextractf128	$0, %ymm11, %xmm11  # xmm11 = [beta,  beta ]

	vmulsd	%xmm10, %xmm2, %xmm0    # alpha * acc_A
	vmulsd	%xmm11, %xmm3, %xmm4    # beta  * acc_B
	vaddsd	%xmm0, %xmm4, %xmm0     # alpha*acc_A + beta*acc_B

	vmovsd	%xmm0, (%rbx, %rdi, 8)  # y[i] = result

	# Restore alpha/beta broadcasts since we destroyed xmm10/xmm11
	vbroadcastsd	%xmm10, %ymm10
	vbroadcastsd	%xmm11, %ymm11

	incq	%rdi
	jmp	.Lrow_loop

.Ldone:
	vzeroupper

	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret

	.size gesummv, .-gesummv
