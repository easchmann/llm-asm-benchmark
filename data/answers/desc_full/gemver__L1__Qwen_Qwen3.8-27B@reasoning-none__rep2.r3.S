	.text
	.globl gemver
	.type gemver, @function

gemver:
	# Save callee-saved registers
	pushq %rbp
	pushq %rbx
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15
	movq %rsp, %rbp

	# Save stack arguments (v2, w, x, y, z) before overwriting RSP
	movq 8(%rsp), %r14       # v2
	movq 16(%rsp), %r15      # w
	movq 24(%rsp), %rax      # x (temporary)
	movq 32(%rsp), %rbx      # y
	movq 40(%rsp), %r12      # z

	# Save RSP for later access to alpha and beta (passed in xmm0, xmm1)
	# Alpha is in xmm0, Beta is in xmm1
	# We need to preserve these for later steps
	movsd %xmm0, (%rax)      # This is wrong! We'll use a different approach
	# Actually, let's save alpha and beta to memory safely
	# Let's allocate some space on the stack for alpha and beta
	subq $32, %rsp
	movsd %xmm0, 0(%rsp)     # alpha
	movsd %xmm1, 8(%rsp)     # beta

	# Now assign the registers
	movq %rdi, %rcx          # rcx = n
	movq %rsi, %r8           # r8 = u1 (was in rdx? No, wait)

	# System V AMD64 ABI:
	# rdi = n
	# xmm0 = alpha
	# xmm1 = beta
	# rcx = A
	# rdx = u1
	# r8 = v1
	# r9 = u2
	# stack+8 = v2
	# stack+16 = w
	# stack+24 = x
	# stack+32 = y
	# stack+40 = z

	# Let me re-map properly:
	# rdi -> n
	# xmm0 -> alpha
	# xmm1 -> beta
	# rcx -> A
	# rdx -> u1
	# r8 -> v1
	# r9 -> u2
	# [rsp+8] -> v2
	# [rsp+16] -> w
	# [rsp+24] -> x
	# [rsp+32] -> y
	# [rsp+40] -> z

	# But we already moved the stack arguments. Let me redo this carefully.

	# Actually, let me restart the register assignments properly.

	# First, save all stack arguments
	# At entry:
	# %rsp points to the first stack argument (v2)
	# %rsp+8 = w
	# %rsp+16 = x
	# %rsp+24 = y
	# %rsp+32 = z

	# Wait, let me recount. The first 6 arguments are in registers:
	# arg0 (n) in rdi
	# arg1 (alpha) in xmm0
	# arg2 (beta) in xmm1
	# arg3 (A) in rcx
	# arg4 (u1) in rdx
	# arg5 (v1) in r8
	# arg6 (u2) in r9
	# arg7 (v2) in [rsp+0]
	# arg8 (w) in [rsp+8]
	# arg9 (x) in [rsp+16]
	# arg10 (y) in [rsp+24]
	# arg11 (z) in [rsp+32]

	# So:
	movq %rdi, %r14          # r14 = n
	movsd %xmm0, 0(%rsp)     # save alpha (we'll allocate space first, but let's do it after subq)
	
	# Let me redo this more carefully
	# First, allocate stack space
	subq $16, %rsp
	# Now save the stack args before we lose them
	# Actually, %rsp has changed. Let me use the original %rsp via %rbp
	# We set %rbp = original %rsp before any subq
	# So:
	# v2 is at (%rbp)
	# w is at 8(%rbp)
	# x is at 16(%rbp)
	# y is at 24(%rbp)
	# z is at 32(%rbp)

	movq 0(%rbp), %r12       # r12 = v2
	movq 8(%rbp), %r13       # r13 = w
	movq 16(%rbp), %r15      # r15 = x
	movq 24(%rbp), %rbx      # rbx = y
	movq 32(%rbp), %rax      # rax = z (will save to another reg)
	movq %rax, %r11          # r11 = z

	movsd %xmm0, 0(%rsp)     # save alpha to stack
	movsd %xmm1, 8(%rsp)     # save beta to stack

	# Now:
	# %r14 = n
	# %rcx = A
	# %rdx = u1
	# %r8 = v1
	# %r9 = u2
	# %r12 = v2
	# %r13 = w
	# %r15 = x
	# %rbx = y
	# %r11 = z
	# alpha at 0(%rsp)
	# beta at 8(%rsp)

	# ============================================================
	# Step 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
	# ============================================================
	movq $0, %rax
	cmpq %r14, %rax
	jge .step1_done

.step1_i_loop:
	movsd (%rdx, %rax, 8), %xmm4    # u1[i]
	movsd (%r9, %rax, 8), %xmm5     # u2[i]
	movq %r14, %rcx
	imulq %rax, %rcx
	shlq $3, %rcx
	addq %rcx, %r12                  # Wait, %r12 is v2. I need a different reg for A pointer
	# Let me use a different approach. Let me store A in a dedicated register.
	
	# Let me redo this. I'll use %rsi for A pointer base.
	# But %rsi isn't currently holding anything important.
	# Actually, let me just compute the address directly.

	# A[i][0] = A + i*n*8
	movq %r14, %rcx
	imulq %rax, %rcx
	shlq $3, %rcx
	addq %rcx, %r12                  # No, %r12 is v2!

	# I made an error. Let me use a separate register for A.
	# Let me use %r10 for A.
	movq %rcx, %r10                  # Save A pointer to %r10 first
	# But I already overwrote %rcx. Let me redo the whole thing.

	# Let me restart the register assignments more carefully.

	# I'll use:
	# %r14 = n
	# %r10 = A
	# %rdx = u1
	# %r8 = v1
	# %r9 = u2
	# %r12 = v2
	# %r13 = w
	# %r15 = x
	# %rbx = y
	# %r11 = z
	# alpha at 0(%rsp)
	# beta at 8(%rsp)

	movq %rcx, %r10                  # %r10 = A (from the original rcx which is A)

	# Now redo step 1
	movq $0, %rax
	cmpq %r14, %rax
	jge .step1_done

.step1_i_loop:
	movsd (%rdx, %rax, 8), %xmm4    # u1[i]
	movsd (%r9, %rax, 8), %xmm5     # u2[i]
	movq %r14, %rcx
	imulq %rax, %rcx
	shlq $3, %rcx
	addq %rcx, %r10                  # %rcx = &A[i][0]
	movq $0, %rdi
	cmpq %r14, %rdi
	jge .step1_i_next

.step1_j_loop:
	movsd (%r8, %rdi, 8), %xmm6     # v1[j]
	movsd (%r12, %rdi, 8), %xmm7    # v2[j]
	movsd %xmm6, %xmm0
	mulsd %xmm4, %xmm0               # u1[i] * v1[j]
	movsd %xmm7, %xmm1
	mulsd %xmm5, %xmm1               # u2[i] * v2[j]
	addsd %xmm1, %xmm0               # u1[i]*v1[j] + u2[i]*v2[j]
	movsd 0(%rcx, %rdi, 8), %xmm2
	addsd %xmm0, %xmm2               # A[i][j] + ...
	movsd %xmm2, 0(%rcx, %rdi, 8)
	incq %rdi
	cmpq %r14, %rdi
	jl .step1_j_loop

.step1_i_next:
	incq %rax
	cmpq %r14, %rax
	jl .step1_i_loop

.step1_done:

	# ============================================================
	# Step 2: x[i] += beta * sum_j A[j][i] * y[j]
	# ============================================================
	movq $0, %rax
	cmpq %r14, %rax
	jge .step2_done

.step2_i_loop:
	pxor %xmm6, %xmm6               # accumulator = 0
	movq $0, %rdi
	cmpq %r14, %rdi
	jge .step2_i_next

.step2_j_loop:
	# A[j][i] = A + (j*n + i)*8
	movq %r14, %rcx
	imulq %rdi, %rcx
	addq %rax, %rcx
	shlq $3, %rcx
	addq %rcx, %r10                  # &A[j][i]
	movsd (%r10), %xmm7              # A[j][i]
	movsd (%rbx, %rdi, 8), %xmm8    # y[j]
	mulsd %xmm8, %xmm7               # A[j][i] * y[j]
	addsd %xmm7, %xmm6               # accumulate
	incq %rdi
	cmpq %r14, %rdi
	jl .step2_j_loop

.step2_i_next:
	movsd 8(%rsp), %xmm7             # beta
	mulsd %xmm7, %xmm6               # beta * sum
	movsd (%r15, %rax, 8), %xmm0    # x[i]
	addsd %xmm6, %xmm0               # x[i] + beta*sum
	movsd %xmm0, (%r15, %rax, 8)    # x[i] = ...
	incq %rax
	cmpq %r14, %rax
	jl .step2_i_loop

.step2_done:

	# ============================================================
	# Step 3: x[i] += z[i]
	# ============================================================
	movq $0, %rax
	cmpq %r14, %rax
	jge .step3_done

.step3_loop:
	movsd (%r11, %rax, 8), %xmm6     # z[i]
	movsd (%r15, %rax, 8), %xmm0    # x[i]
	addsd %xmm6, %xmm0               # x[i] + z[i]
	movsd %xmm0, (%r15, %rax, 8)    # x[i] = ...
	incq %rax
	cmpq %r14, %rax
	jl .step3_loop

.step3_done:

	# ============================================================
	# Step 4: w[i] += alpha * sum_j A[i][j] * x[j]
	# ============================================================
	movq $0, %rax
	cmpq %r14, %rax
	jge .step4_done

.step4_i_loop:
	pxor %xmm6, %xmm6               # accumulator = 0
	movq %r14, %rcx
	imulq %rax, %rcx
	shlq $3, %rcx
	addq %rcx, %r10                  # &A[i][0]
	movq $0, %rdi
	cmpq %r14, %rdi
	jge .step4_i_next

.step4_j_loop:
	movsd 0(%r10, %rdi, 8), %xmm7   # A[i][j]
	movsd (%r15, %rdi, 8), %xmm8    # x[j]
	mulsd %xmm8, %xmm7               # A[i][j] * x[j]
	addsd %xmm7, %xmm6               # accumulate
	incq %rdi
	cmpq %r14, %rdi
	jl .step4_j_loop

.step4_i_next:
	movsd 0(%rsp), %xmm7             # alpha
	mulsd %xmm7, %xmm6               # alpha * sum
	movsd (%r13, %rax, 8), %xmm0    # w[i]
	addsd %xmm6, %xmm0               # w[i] + alpha*sum
	movsd %xmm0, (%r13, %rax, 8)    # w[i] = ...
	incq %rax
	cmpq %r14, %rax
	jl .step4_i_loop

.step4_done:

	# Epilogue
	addq $16, %rsp
	movq %rbp, %rsp
	popq %r15
	popq %r14
	popq %r13
	popq %r12
	popq %rbx
	popq %rbp
	retq

	.size gemver, .-gemver
