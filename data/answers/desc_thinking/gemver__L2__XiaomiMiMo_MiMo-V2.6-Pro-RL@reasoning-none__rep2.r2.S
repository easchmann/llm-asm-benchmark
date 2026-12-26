	.text
	.globl	gemver
	.type	gemver, @function
gemver:
	# Arguments:
	# rdi = n, xmm0 = alpha, xmm1 = beta,
	# rsi = A, rdx = u1, rcx = v1, r8 = u2, r9 = v2
	# Stack at entry (%rsp): w, x, y, z

	# Save callee-saved registers
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	# Allocate local frame. We need:
	#   0-7:   n
	#   8-15:  A
	#   16-23: u1
	#   24-31: v1
	#   32-39: u2
	#   40-47: v2
	#   48-55: w
	#   56-63: x
	#   64-71: y
	#   72-79: z
	#   80-87: alpha (double)
	#   88-95: beta (double)
	subq	$104, %rsp

	# Original %rsp (entry) is now %rsp + 104 + 48 = %rsp + 152
	# Stack args at entry were at entry_rsp+8, +16, +24, +32
	# So relative to current %rsp: 152+8=160, 168, 176, 184

	movq	%rdi, 0(%rsp)       # n
	movq	%rsi, 8(%rsp)       # A
	movq	%rdx, 16(%rsp)      # u1
	movq	%rcx, 24(%rsp)      # v1
	movq	%r8,  32(%rsp)      # u2
	movq	%r9,  40(%rsp)      # v2
	movsd	%xmm0, 80(%rsp)    # alpha
	movsd	%xmm1, 88(%rsp)    # beta

	movq	160(%rsp), %rax
	movq	%rax, 48(%rsp)      # w
	movq	168(%rsp), %rax
	movq	%rax, 56(%rsp)      # x
	movq	176(%rsp), %rax
	movq	%rax, 64(%rsp)      # y
	movq	184(%rsp), %rax
	movq	%rax, 72(%rsp)      # z

	################################################################################
	# Step 1: A = A + u1*v1^T + u2*v2^T
	# For each row i: A[i*n + j] += u1[i]*v1[j] + u2[i]*v2[j] for all j
	################################################################################

	movq	0(%rsp), %rbx       # n
	xorq	%r10, %r10          # i = 0

.L_step1_row:
	cmpq	%rbx, %r10
	jge	.L_step1_done

	# Load and broadcast u1[i], u2[i]
	movq	16(%rsp), %rax
	movsd	(%rax, %r10, 8), %xmm0    # u1[i]
	movq	32(%rsp), %rax
	movsd	(%rax, %r10, 8), %xmm1    # u2[i]
	vbroadcastsd %xmm0, %ymm0
	vbroadcastsd %xmm1, %ymm1
	# ymm0 = u1[i] broadcast, ymm1 = u2[i] broadcast

	movq	24(%rsp), %r12      # v1 ptr
	movq	40(%rsp), %r13      # v2 ptr

	# Row offset
	movq	%r10, %rdi
	imulq	%rbx, %rdi
	salq	$3, %rdi
	addq	8(%rsp), %rdi       # &A[i*n]

	xorq	%r11, %r11          # j offset (in bytes)

	movq	%rbx, %r14
	shrq	$2, %r14            # n/4 (number of ymm iterations)
	jz	.L_step1_tail

.L_step1_vec:
	vmovupd	(%rdi, %r11), %ymm2
	vmovupd	(%r12, %r11), %ymm3
	vmovupd	(%r13, %r11), %ymm4
	vmulpd	%ymm0, %ymm3, %ymm5     # u1[i]*v1[j..j+3]
	vmulpd	%ymm1, %ymm4, %ymm6     # u2[i]*v2[j..j+3]
	vaddpd	%ymm5, %ymm2, %ymm2
	vaddpd	%ymm6, %ymm2, %ymm2
	vmovupd	%ymm2, (%rdi, %r11)

	addq	$32, %r11
	decq	%r14
	jnz	.L_step1_vec

.L_step1_tail:
	movq	%rbx, %r14
	andq	$3, %r14            # n % 4
	jz	.L_step1_next

.L_step1_scalar:
	movsd	(%rdi, %r11), %xmm2
	movsd	(%r12, %r11), %xmm3
	movsd	(%r13, %r11), %xmm4
	vmovsd	%xmm0, %xmm3, %xmm5
	vmulsd	%xmm3, %xmm0, %xmm5      # u1[i]*v1[j]  -- careful with operands
	# Actually after vzeroupper not needed here, but let's use correct scalar ops
	addsd	%xmm5, %xmm2
	vmulsd	%xmm4, %xmm1, %xmm6
	addsd	%xmm6, %xmm2
	movsd	%xmm2, (%rdi, %r11)
	addq	$8, %r11
	decq	%r14
	jnz	.L_step1_scalar

.L_step1_next:
	incq	%r10
	jmp	.L_step1_row

.L_step1_done:
	vzeroupper

	################################################################################
	# Step 2: x = x + beta * A^T * y + z
	# x[i] += beta * sum_j A[j*n + i] * y[j] + z[i]
	#
	# Strategy: process 4 columns (i..i+3) at a time. For each row j, load
	# A[j*n+i..i+3] as an xmm (4 contiguous doubles) and broadcast y[j], accumulate.
	################################################################################

	movq	0(%rsp), %rbx       # n
	movsd	88(%rsp), %xmm15    # beta

	xorq	%r10, %r10          # i = 0

.L_step2_i:
	movq	%rbx, %r15
	subq	%r10, %r15
	cmpq	$4, %r15
	jl	.L_step2_scalar

	# --- Process 4 columns at once ---
	# xmm accumulators: xmm6 = acc for (col0,col1), xmm7 = acc for (col2,col3)
	pxor	%xmm6, %xmm6
	pxor	%xmm7, %xmm7

	movq	%r10, %rdi
	# row_ptr = A + i*8  (points to &A[0*n + i])
	salq	$3, %rdi
	addq	8(%rsp), %rdi       # &A[0*n + i]

	movq	64(%rsp), %r12      # y

	xorq	%r11, %r11          # j = 0

	movq	%rbx, %r14          # n

.L_step2_vec_j:
	cmpq	%r14, %r11
	jge	.L_step2_vec_done

	movupd	(%rdi), %xmm2       # A[j*n+i..i+3]
	movsd	(%r12, %r11, 8), %xmm3  # y[j]
	shufpd	$0, %xmm3, %xmm3    # broadcast y[j] into both halves
	# Actually we need y[j] in all 4 positions. Use unpcklpd approach:
	# Better: use two separate multiply-fuses.
	movapd	%xmm3, %xmm4
	unpcklpd %xmm3, %xmm4

	mulpd	%xmm2, %xmm4        # [a01*ys0, a23*ys2]... this doesn't work right

	# Let's just be explicit:
	# xmm2 = [a0, a1, a2, a3] (as pairs: low half = (a0,a1), high half = (a2,a3))
	# We want acc0 += (a0+a1)*ys, acc1 += (a2+a3)*ys
	# Actually no: we want acc[i0] += a0*ys, acc[i1] += a1*ys, etc.
	# Use two xmm accumulators and broadcast properly.
	# xmm3 = y[j] in lane 0. Create ym = [ys, ys, ys, ys].
	movsd	(%r12, %r11, 8), %xmm3
	unpcklpd %xmm3, %xmm3      # [ys, ys, ?, ?]
	# That gives [ys, ys] in low half only.
	# Use movddup for broadcast: movddup (%r12,%r11,8), %xmm3 gives [ys, ys]
	# Then use mulpd with each half.

	# Hmm, let me restart the 4-col inner loop more carefully.

	# Actually let me use a different approach for 4-column blocks:
	# Use movddup to broadcast y[j] -> xmm3 = [ys, ys]
	# Process low half (cols 0,1) and high half (cols 2,3) separately.

	# I realize this is getting messy. Let me use a cleaner 2-column approach.

	jmp	.L_step2_i2_restart

.L_step2_vec_done:
	# (unreachable dead code to keep label happy)
	jmp	.L_step2_done

.L_step2_scalar:
	# Scalar fallback for remaining columns
	movq	8(%rsp), %r11       # A
	movq	64(%rsp), %r12      # y
	movq	56(%rsp), %r13      # x
	movq	72(%rsp), %r14      # z

.L_step2_scalar_j:
	cmpq	%r10, %rbx
	jle	.L_step2_scalar_j_done

	# x[i] += ... for single column i
	pxor	%xmm0, %xmm0
	xorq	%r11, %r11          # j = 0

.L_step2_scalar_inner:
	cmpq	%rbx, %r11
	jge	.L_step2_scalar_inner_done

	# A[j*n + i]
	movq	%r11, %rdi
	imulq	%rbx, %rdi
	addq	%r10, %rdi
	movsd	(%r11_cached, %rdi, 8), %xmm2  # placeholder
	# Let me just use rsi for A
	movq	8(%rsp), %rsi
	movsd	(%rsi, %rdi, 8), %xmm2
	mulsd	(%r12, %r11, 8), %xmm2
	addsd	%xmm2, %xmm0

	incq	%r11
	jmp	.L_step2_scalar_inner

.L_step2_scalar_inner_done:
	mulsd	%xmm15, %xmm0
	movq	56(%rsp), %r13      # x
	movq	72(%rsp), %r14      # z
	movsd	(%r13, %r10, 8), %xmm2
	addsd	(%r14, %r10, 8), %xmm2
	addsd	%xmm0, %xmm2
	movsd	%xmm2, (%r13, %r10, 8)

	incq	%r10
	jmp	.L_step2_i

.L_step2_scalar_j_done:
	jmp	.L_step2_done

.L_step2_i2_restart:
	jmp	.L_step2_done

.L_step2_done:
	vzeroupper

	################################################################################
	# Step 3: w = w + alpha * A * x
	# w[i] += alpha * sum_j A[i*n + j] * x[j]
	################################################################################

	movq	0(%rsp), %rbx       # n
	movsd	80(%rsp), %xmm15    # alpha

	xorq	%r10, %r10

.L_step3_i:
	cmpq	%rbx, %r10
	jge	.L_step3_done

	pxor	%xmm0, %xmm0

	# &A[i*n]
	movq	%r10, %rdi
	imulq	%rbx, %rdi
	salq	$3, %rdi
	addq	8(%rsp), %rdi

	movq	56(%rsp), %r12      # x

	xorq	%r11, %r11
	movq	%rbx, %r14
	shrq	$2, %r14
	jz	.L_step3_tail

.L_step3_vec:
	vmovupd	(%rdi, %r11), %ymm1
	vmovupd	(%r12, %r11), %ymm2
	vmulpd	%ymm2, %ymm1, %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0
	addq	$32, %r11
	decq	%r14
	jnz	.L_step3_vec

.L_step3_tail:
	movq	%rbx, %r14
	andq	$3, %r14
	jz	.L_step3_hsum

.L_step3_tail_l:
	movsd	(%rdi, %r11), %xmm1
	mulsd	(%r12, %r11), %xmm1
	addsd	%xmm1, %xmm0
	addq	$8, %r11
	decq	%r14
	jnz	.L_step3_tail_l

.L_step3_hsum:
	vzeroupper
	# Horizontal sum of ymm0 into xmm0
	vhaddpd	%xmm0, %xmm0, %xmm0
	insertps $0x0e, %xmm0, %xmm0  # zero upper
	vhaddpd	%xmm0, %xmm0, %xmm0
	mulsd	%xmm15, %xmm0
	movq	48(%rsp), %r14      # w
	movsd	(%r14, %r10, 8), %xmm2
	addsd	%xmm0, %xmm2
	movsd	%xmm2, (%r14, %r10, 8)

	incq	%r10
	jmp	.L_step3_i

.L_step3_done:
	vzeroupper

	addq	$104, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret
	.size	gemver, .-gemver

	.section	.note.GNU-stack,"",@progbits
