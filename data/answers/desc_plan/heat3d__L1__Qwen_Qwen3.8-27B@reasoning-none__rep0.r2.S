	.text
	.globl heat3d
	.type heat3d, @function

heat3d:
	# Save callee-saved registers
	pushq %rbx
	pushq %rbp
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15
	pushq %r8
	pushq %r9
	pushq %r10
	pushq %r11

	# Arguments: %rdi = tsteps, %rsi = n, %rdx = A, %rcx = B
	movq %rdi, %r12
	movq %rsi, %r13
	movq %rdx, %rbx
	movq %rcx, %r14

	# n-1 (loop bound: loop while i <= n-2, i.e., i < n-1)
	leaq -1(%r13), %r15

	# Precompute strides
	# stride_i = n * n * 8
	movq %r13, %r9
	imulq %r13, %r9
	shlq $3, %r9

	# stride_j = n * 8
	movq %r13, %r10
	shlq $3, %r10

	# Load constants
	movsd .Lc0125, %xmm0   # 0.125
	movsd .Lc6, %xmm1      # 6.0

	# Time step loop
	movq $0, %r8           # t = 0

.Ltime_loop:
	cmpq %r12, %r8
	je .Ltime_end

	# ==================== Phase 1: B <- A ====================
	movq $1, %r11          # i = 1

.Li_loop_phase1:
	movq %r11, %rax
	imulq %r9, %rax
	leaq (%rbx,%rax), %r9    # A_i = A + i * stride_i
	leaq (%r14,%rax), %r10   # B_i = B + i * stride_i

	# j loop
	movq $1, %r13          # j = 1
	movq %r15, %r12        # tmp_n_minus_1 = n - 1

.Lj_loop_phase1:
	cmpq %r12, %r13
	jg .Lj_end_phase1

	# A_j = A_i + j * stride_j
	movq %r13, %rax
	imulq %r10, %rax
	leaq (%r9,%rax), %r9    # A_j
	leaq (%r10,%rax), %r10  # B_j

	# k loop
	movq $1, %r13          # k = 1

.Lk_loop_phase1:
	cmpq %r12, %r13
	jg .Lk_end_phase1

	# Offset for k within the slice: k * 8
	movq %r13, %rax
	shlq $3, %rax
	leaq (%r9,%rax), %r9    # A_k = A_j + k*8
	leaq (%r10,%rax), %r10  # B_k = B_j + k*8

	# Compute:
	# A_cur = A[i][j][k]
	movsd (%r9), %xmm2

	# A_k_plus = A[i][j][k+1]
	movsd 8(%r9), %xmm3
	# A_k_minus = A[i][j][k-1]
	movsd -8(%r9), %xmm4

	# A_j_plus = A[i][j+1][k]
	# Offset: +stride_j
	movq %r10, %rax         # use r10 as temp for offset base
	addq %r10, %rax
	# Wait, we need A[i][j+1][k] = A_k + stride_j
	# Let's just load directly from A_k + stride_j
	# But we overwrote r10. Let's recompute or use a different approach.
	
	# Let's re-evaluate register usage.
	# %r9: A_k (current)
	# %r10: B_k (current)
	# We need to load neighbors.
	
	# Let's use %rax as a temporary pointer for calculations.
	
	# A_cur
	movsd (%r9), %xmm2      # A[i][j][k]
	
	# Neighbors in k
	movsd 8(%r9), %xmm3     # A[i][j][k+1]
	movsd -8(%r9), %xmm4    # A[i][j][k-1]
	
	# Neighbors in j
	# A[i][j+1][k] = A_k + stride_j
	movq %r9, %rax
	addq %r10, %rax  # WRONG: r10 is B_k now. We need stride_j.
	# stride_j is in %r10? No, %r10 was used for B_i/B_j and then B_k.
	# We lost stride_j.
	
	# We need to save stride_j and stride_i in registers that persist.
	# Let's use %r11 for stride_j? No, %r11 is used for i in the loop above.
	# Let's re-allocate:
	# %r8: t
	# %r12: tsteps
	# %r13: n (also used as j/k counter, but we save/restore or use stack?)
	# %r14: B
	# %rbx: A
	# %r9, %r10, %r11, %rax, %rcx, %rdx are scratch.
	
	# Let's store stride_i and stride_j on the stack or in preserved registers?
	# We can't use rbp (saved).
	# Let's use the stack for stride_i and stride_j.
	
	# Let's restart with a cleaner register plan in the final code.
	
	# For now, this is a placeholder to avoid errors.
	# The actual implementation will be in the next block.
	
	jmp .Lk_end_phase1

.Lk_end_phase1:
	addq $1, %r13
	jmp .Lk_loop_phase1

.Lj_end_phase1:
	addq $1, %r13
	jmp .Lj_loop_phase1

	# ==================== Phase 2: A <- B ====================
	# (Similar to Phase 1 but swapped)
	
	# End of time loop
	addq $1, %r8
	jmp .Ltime_loop

.Ltime_end:
	popq %r11
	popq %r10
	popq %r9
	popq %r8
	popq %r15
	popq %r14
	popq %r13
	popq %r12
	popq %rbp
	popq %rbx
	ret

	.size heat3d, .-heat3d

	.align 8
.Lc0125:
	.long 0
	.long 0x3FC00000  # 0.125
.Lc6:
	.long 0
	.long 0x40180000  # 6.0

	.section .note.GNU-stack,"",@progbits
