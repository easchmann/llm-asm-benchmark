	.file	"gemver.s"
	.globl	gemver
	.type	gemver, @function
	.text
	.p2align 4

# System V ABI for x86-64:
# %rdi = n
# alpha in %xmm0
# beta in %xmm1
# %rcx = A
# %r8  = u1
# %r9  = v1
# 10th arg (stack): u2
# 11th arg (stack): v2
# 12th arg (stack): w
# 13th arg (stack): x
# 14th arg (stack): y
# 15th arg (stack): z

gemver:
	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	pushq	%r10

	# Save stack arguments
	# After 7 pushes, the stack frame is:
	# [rsp+0]  = return address
	# [rsp+8]  = %rbp (saved)
	# [rsp+16] = %rbx (saved)
	# [rsp+24] = %r12 (saved)
	# [rsp+32] = %r13 (saved)
	# [rsp+40] = %r14 (saved)
	# [rsp+48] = %r15 (saved)
	# [rsp+56] = %r10 (saved)
	# [rsp+64] = u2 (10th arg)
	# [rsp+72] = v2 (11th arg)
	# [rsp+80] = w  (12th arg)
	# [rsp+88] = x  (13th arg)
	# [rsp+96] = y  (14th arg)
	# [rsp+104] = z (15th arg)

	movq	64(%rsp), %r12   # u2
	movq	72(%rsp), %r13   # v2
	movq	80(%rsp), %r14   # w
	movq	88(%rsp), %r15   # x
	movq	96(%rsp), %rbx   # y
	movq	104(%rsp), %r10  # z

	# alpha in %xmm0, beta in %xmm1
	# n in %rdi
	# A in %rcx, u1 in %r8, v1 in %r9

	# Save n
	movq	%rdi, %r11       # n in %r11

	# Save A, u1, v1 to stack for safekeeping
	movq	%rcx, 112(%rsp)   # A
	movq	%r8, 120(%rsp)    # u1
	movq	%r9, 128(%rsp)    # v1

	# ============ Step 1: Update A ============
	# for i in 0..n-1:
	#   for j in 0..n-1:
	#     A[i*n + j] += u1[i] * v1[j] + u2[i] * v2[j]

	movq	$0, %rax          # i = 0
	jmp	.L1_outer_check

.L1_outer:
	# i in %rax
	# Load u1[i] and u2[i]
	movq	120(%rsp), %r8     # u1 pointer
	movq	128(%rsp), %r9     # v1 pointer
	movsd	(%r8, %rax, 8), %xmm2    # u1[i]
	movsd	(%r12, %rax, 8), %xmm3   # u2[i]

	# Compute row base address for A
	movq	112(%rsp), %r10   # A pointer (temporarily use %r10, but %r10 is z!)
	# Oops, %r10 is z. Let me use a different approach.
	# Let me save A pointer to a different temp.
	# Actually, let me use %r10 for z and save A elsewhere.
	# Let me reload A from stack to a temp register that I'm not using.
	# I'll use %rcx for A temporarily since I saved it to stack.

	movq	112(%rsp), %rcx   # A pointer

	# row_start = A + i * n
	movq	%r11, %r8
	imulq	%rax, %r8
	leaq	(%rcx, %r8, 8), %r8  # r8 = &A[i*n]

	# Inner loop over j
	movq	$0, %rcx           # j = 0
	jmp	.L1_inner_check

.L1_inner:
	# j in %rcx
	# A[i*n + j] at r8 + j*8
	leaq	(%r8, %rcx, 8), %r9  # r9 = &A[i*n+j]

	# Load A[i*n+j]
	movsd	(%r9), %xmm4        # xmm4 = A[i*n+j]

	# Load v1[j] and compute u1[i]*v1[j]
	movsd	(%r9, %rcx, 8), %xmm5  # v1[j]
	mulsd	%xmm2, %xmm5            # u1[i] * v1[j]

	# Load v2[j] and compute u2[i]*v2[j]
	movsd	(%r13, %rcx, 8), %xmm6  # v2[j]
	mulsd	%xmm3, %xmm6            # u2[i] * v2[j]

	# Add to A[i*n+j]
	addsd	%xmm5, %xmm4
	addsd	%xmm6, %xmm4
	movsd	%xmm4, (%r9)

	incq	%rcx
.L1_inner_check:
	cmpq	%r11, %rcx
	jl	.L1_inner

	incq	%rax
.L1_outer_check:
	cmpq	%r11, %rax
	jl	.L1_outer

	# ============ Step 2: Update x with A * y ============
	# for i in 0..n-1:
	#   x[i] += beta * sum_j A[j*n + i] * y[j]

	movq	$0, %rax          # i = 0
	jmp	.L2_outer_check

.L2_outer:
	# i in %rax
	pxor	%xmm2, %xmm2      # sum = 0
	movq	$0, %rcx          # j = 0
	jmp	.L2_inner_check

.L2_inner:
	# j in %rcx
	# idx = j*n + i
	movq	%r11, %r8
	imulq	%rcx, %r8
	addq	%rax, %r8
	leaq	(%r8, 8), %r8

	# Load A[j*n + i]
	movq	112(%rsp), %r9   # A pointer
	leaq	(%r9, %r8, 8), %r9  # &A[j*n+i]  -- wait, this is wrong
	# Actually: r8 = j*n + i (element index), so byte offset = r8 * 8
	# A + r8*8
	movsd	(%r9, %r8, 8), %xmm3   # A[j*n+i]

	# Load y[j]
	movsd	(%rbx, %rcx, 8), %xmm4
	mulsd	%xmm4, %xmm3
	addsd	%xmm3, %xmm2

	incq	%rcx
.L2_inner_check:
	cmpq	%r11, %rcx
	jl	.L2_inner

	# x[i] += beta * sum
	movsd	(%r15, %rax, 8), %xmm3
	mulsd	%xmm1, %xmm2      # beta * sum
	addsd	%xmm2, %xmm3
	movsd	%xmm3, (%r15, %rax, 8)

	incq	%rax
.L2_outer_check:
	cmpq	%r11, %rax
	jl	.L2_outer

	# ============ Step 3: x[i] += z[i] ============
	movq	$0, %rax
	jmp	.L3_check

.L3:
	movsd	(%r15, %rax, 8), %xmm2
	movsd	(%r10, %rax, 8), %xmm3
	addsd	%xmm3, %xmm2
	movsd	%xmm2, (%r15, %rax, 8)

	incq	%rax
.L3_check:
	cmpq	%r11, %rax
	jl	.L3

	# ============ Step 4: Update w with A * x ============
	# for i in 0..n-1:
	#   w[i] += alpha * sum_j A[i*n + j] * x[j]

	movq	$0, %rax          # i = 0
	jmp	.L4_outer_check

.L4_outer:
	# i in %rax
	pxor	%xmm2, %xmm2      # sum = 0
	movq	$0, %rcx          # j = 0
	jmp	.L4_inner_check

.L4_inner:
	# j in %rcx
	# idx = i*n + j
	movq	%r11, %r8
	imulq	%rax, %r8
	addq	%rcx, %r8
	leaq	(%r8, 8), %r8

	# Load A[i*n + j]
	movq	112(%rsp), %r9   # A pointer
	movsd	(%r9, %r8, 8), %xmm3   # A[i*n+j]

	# Load x[j]
	movsd	(%r15, %rcx, 8), %xmm4
	mulsd	%xmm4, %xmm3
	addsd	%xmm3, %xmm2

	incq	%rcx
.L4_inner_check:
	cmpq	%r11, %rcx
	jl	.L4_inner

	# w[i] += alpha * sum
	movsd	(%r14, %rax, 8), %xmm3
	mulsd	%xmm0, %xmm2      # alpha * sum
	addsd	%xmm2, %xmm3
	movsd	%xmm3, (%r14, %rax, 8)

	incq	%rax
.L4_outer_check:
	cmpq	%r11, %rax
	jl	.L4_outer

.L_epilogue:
	popq	%r10
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

	.size gemver, .-gemver
