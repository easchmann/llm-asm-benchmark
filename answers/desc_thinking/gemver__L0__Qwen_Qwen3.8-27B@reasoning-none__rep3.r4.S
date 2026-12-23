	.file	"gemver.s"
	.globl	gemver
	.type	gemver, @function
	.text
	.p2align 4

# System V ABI for x86-64:
# %rdi = n
# alpha in %xmm0
# beta in %xmm1
# %rsi = A
# %rdx = u1
# %rcx = v1
# %r8  = u2
# %r9  = v2
# 10th arg (stack): w
# 11th arg (stack): x
# 12th arg (stack): y
# 13th arg (stack): z

gemver:
	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	pushq	%r10
	pushq	%r11

	# Save stack arguments
	# After 8 pushes, the stack frame is:
	# [rsp+0]  = return address
	# [rsp+8]  = %rbp (saved)
	# [rsp+16] = %rbx (saved)
	# [rsp+24] = %r12 (saved)
	# [rsp+32] = %r13 (saved)
	# [rsp+40] = %r14 (saved)
	# [rsp+48] = %r15 (saved)
	# [rsp+56] = %r10 (saved)
	# [rsp+64] = %r11 (saved)
	# [rsp+72] = w  (10th arg)
	# [rsp+80] = x  (11th arg)
	# [rsp+88] = y  (12th arg)
	# [rsp+96] = z  (13th arg)

	movq	72(%rsp), %r12   # w
	movq	80(%rsp), %r13   # x
	movq	88(%rsp), %r14   # y
	movq	96(%rsp), %r15   # z

	# n in %rdi
	# A in %rsi, u1 in %rdx, v1 in %rcx
	# u2 in %r8, v2 in %r9
	# alpha in %xmm0, beta in %xmm1

	# Save n
	movq	%rdi, %r11       # n in %r11

	# Save pointers to stack for safekeeping
	movq	%rsi, 104(%rsp)   # A
	movq	%rdx, 112(%rsp)   # u1
	movq	%rcx, 120(%rsp)   # v1

	# ============ Step 1: Update A ============
	# for i in 0..n-1:
	#   for j in 0..n-1:
	#     A[i*n + j] += u1[i] * v1[j] + u2[i] * v2[j]

	movq	$0, %rax          # i = 0
	jmp	.L1_outer_check

.L1_outer:
	# i in %rax
	# Load u1[i] and u2[i]
	movq	112(%rsp), %r8     # u1 pointer
	movq	120(%rsp), %r9     # v1 pointer
	movsd	(%r8, %rax, 8), %xmm2    # u1[i]
	movsd	(%r8, %rax, 8), %xmm3   # u2[i]  -- wait, this is wrong, u2 is in a different array

	# Let me reload u2 pointer
	movq	8(%rsp), %r10  # Hmm, this is getting messy. Let me restructure.

	# Actually, let me just reload the pointers properly.
	movq	%r8, %r10       # save u1
	movq	%r9, %r10       # no, this is overwriting

	# I need to save the original u2 and v2 pointers. They were in %r8 and %r9.
	# But I've overwritten %r8 and %r9. Let me save them first.

	# Let me start over with a cleaner approach.

	movq	112(%rsp), %r10   # u1
	movq	120(%rsp), %r11   # v1  -- wait, r11 is n!

	# I need more registers. Let me use the stack more.

	# Save A, u1, v1, u2, v2 to stack
	movq	%rsi, 104(%rsp)   # A
	movq	%rdx, 112(%rsp)   # u1
	movq	%rcx, 120(%rsp)   # v1
	movq	%r8, 128(%rsp)    # u2
	movq	%r9, 136(%rsp)    # v2

	# Now reload what we need
	movq	$0, %rax          # i = 0
	jmp	.L1_outer_check

.L1_outer:
	# i in %rax
	movq	112(%rsp), %r8     # u1 pointer
	movq	128(%rsp), %r9     # u2 pointer
	movsd	(%r8, %rax, 8), %xmm2    # u1[i]
	movsd	(%r9, %rax, 8), %xmm3   # u2[i]

	# Compute row base address for A
	movq	104(%rsp), %r10   # A pointer
	movq	%r11, %r8
	imulq	%rax, %r8
	leaq	(%r10, %r8, 8), %r8  # r8 = &A[i*n]

	# Inner loop over j
	movq	$0, %rcx           # j = 0
	jmp	.L1_inner_check

.L1_inner:
	# j in %rcx
	# Load v1[j] and v2[j]
	movq	120(%rsp), %r9     # v1 pointer
	movq	136(%rsp), %r15    # v2 pointer
	movsd	(%r9, %rcx, 8), %xmm5  # v1[j]
	movsd	(%r15, %rcx, 8), %xmm6 # v2[j]

	# Compute u1[i]*v1[j] and u2[i]*v2[j]
	mulsd	%xmm2, %xmm5            # u1[i] * v1[j]
	mulsd	%xmm3, %xmm6            # u2[i] * v2[j]

	# Load A[i*n+j] and update
	leaq	(%r8, %rcx, 8), %r10  # r10 = &A[i*n+j]
	movsd	(%r10), %xmm4        # A[i*n+j]
	addsd	%xmm5, %xmm4
	addsd	%xmm6, %xmm4
	movsd	%xmm4, (%r10)

	incq	%rcx
.L1_inner_check:
	cmpq	%r11, %rcx
	jl	.L1_inner

	incq	%rax
.L1_outer_check:
	cmpq	%r11, %rax
	jl	.L1_outer

	# ============ Step 2: Update x with A^T * y ============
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

	# Load A[j*n + i]
	movq	104(%rsp), %r9   # A pointer
	movsd	(%r9, %r8, 8), %xmm3   # A[j*n+i]

	# Load y[j]
	movsd	(%r14, %rcx, 8), %xmm4
	mulsd	%xmm4, %xmm3
	addsd	%xmm3, %xmm2

	incq	%rcx
.L2_inner_check:
	cmpq	%r11, %rcx
	jl	.L2_inner

	# x[i] += beta * sum
	movsd	(%r13, %rax, 8), %xmm3
	mulsd	%xmm1, %xmm2      # beta * sum
	addsd	%xmm2, %xmm3
	movsd	%xmm3, (%r13, %rax, 8)

	incq	%rax
.L2_outer_check:
	cmpq	%r11, %rax
	jl	.L2_outer

	# ============ Step 3: x[i] += z[i] ============
	movq	$0, %rax
	jmp	.L3_check

.L3:
	movsd	(%r13, %rax, 8), %xmm2
	movsd	(%r15, %rax, 8), %xmm3
	addsd	%xmm3, %xmm2
	movsd	%xmm2, (%r13, %rax, 8)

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

	# Load A[i*n + j]
	movq	104(%rsp), %r9   # A pointer
	movsd	(%r9, %r8, 8), %xmm3   # A[i*n+j]

	# Load x[j]
	movsd	(%r13, %rcx, 8), %xmm4
	mulsd	%xmm4, %xmm3
	addsd	%xmm3, %xmm2

	incq	%rcx
.L4_inner_check:
	cmpq	%r11, %rcx
	jl	.L4_inner

	# w[i] += alpha * sum
	movsd	(%r12, %rax, 8), %xmm3
	mulsd	%xmm0, %xmm2      # alpha * sum
	addsd	%xmm2, %xmm3
	movsd	%xmm3, (%r12, %rax, 8)

	incq	%rax
.L4_outer_check:
	cmpq	%r11, %rax
	jl	.L4_outer

.L_epilogue:
	popq	%r11
	popq	%r10
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

	.size gemver, .-gemver
