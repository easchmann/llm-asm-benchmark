	.text
	.globl gemver
	.type gemver, @function
	.p2align 4

# System V calling convention for x86-64
# Arguments:
# 1: rdi = n (long)
# 2: xmm0 = alpha (double)
# 3: xmm1 = beta (double)
# 4: rsi = A (double *)
# 5: rdx = u1 (const double *)
# 6: rcx = v1 (const double *)
# 7: r8  = u2 (const double *)
# 8: r9  = v2 (const double *)
# 9: [rsp+8] = w (double *)
# 10: [rsp+16] = x (double *)
# 11: [rsp+24] = y (const double *)
# 12: [rsp+32] = z (const double *)

# Stack layout after function entry (before we set up our frame):
# At function entry, RSP points to the first stack argument.
# We push RBP, so the old RSP is now at [RBP+8].
# Stack args are at:
# w  -> [RBP+16]  (old RSP + 8)
# x  -> [RBP+24]  (old RSP + 16)
# y  -> [RBP+32]  (old RSP + 24)
# z  -> [RBP+40]  (old RSP + 32)

# We need to preserve callee-saved registers: RBP, RBX, R12, R13, R14, R15.
# We will use:
# R12: A pointer
# R13: u1 pointer
# R14: n
# R15: v1 pointer
# RBX: scratch
# We also need to save alpha and beta (xmm0, xmm1) on the stack since we clobber XMMs.

# Stack frame:
# Push RBP
# Move RSP to RBP
# Subtract space for:
#   - 5 callee-saved regs (RBX, R12, R13, R14, R15) = 40 bytes
#   - alpha, beta = 16 bytes
#   - Total = 56 bytes.
#   - Align to 16 bytes. 56 is 16*3 + 8. So we need 64 bytes to keep RSP 16-byte aligned?
#   - At entry, RSP is 16-byte aligned.
#   - Push RBP: RSP is -8 (not aligned).
#   - We need RSP to be 16-byte aligned for AVX instructions that require it (though we use unaligned loads, it's good practice).
#   - Actually, AVX loads/stores like vmovupd do not require 16-byte alignment.
#   - However, let's allocate 64 bytes to be safe and simple.
#   - subq $64, %rsp
#   - Save regs at -8(%rbp) to -40(%rbp)
#   - Save alpha, beta at -48(%rbp), -56(%rbp)

gemver:
	pushq	%rbp
	movq	%rsp, %rbp
	subq	$64, %rsp

	# Save callee-saved registers
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	# Save alpha and beta
	movsd	%xmm0, -48(%rbp)
	movsd	%xmm1, -56(%rbp)

	# Map arguments to registers
	movq	%rdi, %r14		# R14 = n
	movq	%rsi, %r12		# R12 = A
	movq	%rdx, %r13		# R13 = u1
	movq	%rcx, %r15		# R15 = v1
	movq	%r8, %r11		# R11 = u2
	movq	%r9, %r10		# R10 = v2

	# Load stack arguments
	# w is at old RSP + 8. Old RSP = RBP + 8. So w is at RBP + 16.
	movq	16(%rbp), %rcx	# RCX = w
	movq	24(%rbp), %rdx	# RDX = x
	movq	32(%rbp), %r8		# R8 = y
	movq	40(%rbp), %r9		# R9 = z

# ========================================================================
# Phase 1: A[i][j] += u1[i] * v1[j] + u2[i] * v2[j]
# ========================================================================
	movq	$0, %rax
.Lp1_loop_i:
	cmpq	%r14, %rax
	jge	.Lp1_done

	# Load u1[i] and u2[i]
	movsd	(%r13,%rax,8), %xmm6	# XMM6 = u1[i]
	movsd	(%r11,%rax,8), %xmm7	# XMM7 = u2[i]

	# Compute row pointer: A + i * n
	movq	%rax, %rdi
	imulq	%r14, %rdi
	lea	(%r12,%rdi,8), %rdi	# RDI = &A[i][0]

	# Inner loop over j
	movq	$0, %rbx
.Lp1_loop_j:
	cmpq	%r14, %rbx
	jge	.Lp1_j_done

	# Check if we can process 8 elements
	movq	%rbx, %rsi
	addq	$8, %rsi
	cmpq	%r14, %rsi
	jge	.Lp1_scalar_tail

	# Vectorized body (8 doubles)
	lea	(%rdi,%rbx,8), %rsi	# RSI = &A[i][rbx]

	vmovupd	(%r15,%rbx,8), %ymm0	# YMM0 = v1[j..j+7]
	vmovupd	(%r10,%rbx,8), %ymm1	# YMM1 = v2[j..j+7]
	vmovupd	(%rsi), %ymm2		# YMM2 = A[i][j..j+7]

	vbroadcastsd	%xmm6, %ymm3	# YMM3 = broadcast u1[i]
	vbroadcastsd	%xmm7, %ymm4	# YMM4 = broadcast u2[i]

	vmulpd	%ymm3, %ymm0, %ymm5	# YMM5 = u1 * v1
	vmulpd	%ymm4, %ymm1, %ymm6	# YMM6 = u2 * v2
	vaddpd	%ymm5, %ymm6, %ymm7	# YMM7 = u1*v1 + u2*v2
	vaddpd	%ymm7, %ymm2, %ymm8	# YMM8 = A + (u1*v1 + u2*v2)
	vmovupd	%ymm8, (%rsi)		# Store back

	addq	$8, %rbx
	jmp	.Lp1_loop_j

.Lp1_scalar_tail:
	# Scalar tail
	movsd	(%r15,%rbx,8), %xmm0	# XMM0 = v1[j]
	movsd	(%r10,%rbx,8), %xmm1	# XMM1 = v2[j]
	mulsd	%xmm6, %xmm0		# XMM0 = u1 * v1
	mulsd	%xmm7, %xmm1		# XMM1 = u2 * v2
	addsd	%xmm1, %xmm0		# XMM0 = sum
	movsd	(%rdi,%rbx,8), %xmm1	# XMM1 = A[i][j]
	addsd	%xmm0, %xmm1		# XMM1 = A + sum
	movsd	%xmm1, (%rdi,%rbx,8)

	addq	$1, %rbx
	jmp	.Lp1_loop_j

.Lp1_j_done:
	addq	$1, %rax
	jmp	.Lp1_loop_i
.Lp1_done:

# ========================================================================
# Phase 2: x[i] += beta * sum_{j} A[j][i] * y[j]
# This is x += beta * (A^T * y)
# ========================================================================
	movq	$0, %rax
.Lp2_loop_i:
	cmpq	%r14, %rax
	jge	.Lp2_done

	# Compute dot product: sum_j A[j][i] * y[j]
	vxorpd	%xmm0, %xmm0, %xmm0	# XMM0 accumulator = 0
	movq	$0, %rbx
.Lp2_loop_j:
	cmpq	%r14, %rbx
	jge	.Lp2_j_done

	# A[j][i] is at A + (j*n + i) * 8
	movq	%rbx, %rdi
	imulq	%r14, %rdi
	addq	%rax, %rdi
	movsd	(%r12,%rdi,8), %xmm1	# XMM1 = A[j][i]
	movsd	(%r8,%rbx,8), %xmm2	# XMM2 = y[j]
	mulsd	%xmm1, %xmm2		# XMM2 = A[j][i] * y[j]
	addsd	%xmm2, %xmm0		# accumulate

	addq	$1, %rbx
	jmp	.Lp2_loop_j

.Lp2_j_done:
	# x[i] += beta * sum
	movsd	-56(%rbp), %xmm1		# XMM1 = beta
	mulsd	%xmm0, %xmm1		# XMM1 = beta * sum
	movsd	(%rdx,%rax,8), %xmm2	# XMM2 = x[i]
	addsd	%xmm1, %xmm2		# XMM2 = x[i] + beta*sum
	movsd	%xmm2, (%rdx,%rax,8)

	addq	$1, %rax
	jmp	.Lp2_loop_i
.Lp2_done:

# ========================================================================
# Phase 3: x[i] += z[i]
# ========================================================================
	movq	$0, %rax
.Lp3_loop:
	cmpq	%r14, %rax
	jge	.Lp3_done

	movq	%rax, %rbx
	addq	$8, %rbx
	cmpq	%r14, %rbx
	jge	.Lp3_scalar

	# Vectorized (8 doubles)
	vmovupd	(%rdx,%rax,8), %ymm0	# YMM0 = x[i..i+7]
	vmovupd	(%r9,%rax,8), %ymm1	# YMM1 = z[i..i+7]
	vaddpd	%ymm1, %ymm0, %ymm2	# YMM2 = x + z
	vmovupd	%ymm2, (%rdx,%rax,8)

	addq	$8, %rax
	jmp	.Lp3_loop

.Lp3_scalar:
	movsd	(%rdx,%rax,8), %xmm0
	movsd	(%r9,%rax,8), %xmm1
	addsd	%xmm1, %xmm0
	movsd	%xmm0, (%rdx,%rax,8)

	addq	$1, %rax
	jmp	.Lp3_loop
.Lp3_done:

# ========================================================================
# Phase 4: w[i] += alpha * sum_{j} A[i][j] * x[j]
# This is w += alpha * (A * x)
# ========================================================================
	movq	$0, %rax
.Lp4_loop_i:
	cmpq	%r14, %rax
	jge	.Lp4_done

	# Compute row pointer: A + i * n
	movq	%rax, %rdi
	imulq	%r14, %rdi
	lea	(%r12,%rdi,8), %rdi	# RDI = &A[i][0]

	# Compute dot product: sum_j A[i][j] * x[j]
	# We use YMM0 for accumulation.
	vxorpd	%ymm0, %ymm0, %ymm0	# YMM0 = 0
	movq	$0, %rbx
.Lp4_loop_j:
	cmpq	%r14, %rbx
	jge	.Lp4_j_done

	movq	%rbx, %rsi
	addq	$8, %rsi
	cmpq	%r14, %rsi
	jge	.Lp4_scalar

	# Vectorized (8 doubles)
	vmovupd	(%rdi,%rbx,8), %ymm1	# YMM1 = A[i][j..j+7]
	vmovupd	(%rdx,%rbx,8), %ymm2	# YMM2 = x[j..j+7]
	vfmadd231pd	%ymm1, %ymm2, %ymm0	# YMM0 += A[i][j] * x[j]

	addq	$8, %rbx
	jmp	.Lp4_loop_j

.Lp4_scalar:
	# Scalar tail
	# Load scalar A[i][j] and x[j]
	movsd	(%rdi,%rbx,8), %xmm1
	movsd	(%rdx,%rbx,8), %xmm2
	mulsd	%xmm1, %xmm2
	# Add to the first lane of YMM0?
	# It's easier to add to a scalar accumulator and then add at the end,
	# or just add to XMM0 (lower 128 bits of YMM0) if we reduce at the end.
	# Since YMM0 is used for vector accumulation, let's add the scalar result to the first element of YMM0.
	# But that's awkward. Let's use a separate scalar sum?
	# No, let's just add to XMM0. At the end, we reduce YMM0.
	# The reduction will sum all 8 lanes. If we added to lane 0, it will be included.
	addsd	%xmm2, %xmm0

	addq	$1, %rbx
	jmp	.Lp4_loop_j

.Lp4_j_done:
	# Reduce YMM0 to scalar sum
	# YMM0 contains 8 partial sums.
	vextractf128	$1, %ymm0, %xmm1	# XMM1 = high 4 lanes of YMM0
	haddpd	%xmm1, %xmm0		# XMM0 = sum of pairs
	haddpd	%xmm0, %xmm0		# XMM0 = sum of all 8 lanes
	movsd	%xmm0, %xmm1		# XMM1 = scalar sum

	# w[i] += alpha * sum
	movsd	-48(%rbp), %xmm2		# XMM2 = alpha
	mulsd	%xmm1, %xmm2		# XMM2 = alpha * sum
	movsd	(%rcx,%rax,8), %xmm3	# XMM3 = w[i]
	addsd	%xmm2, %xmm3		# XMM3 = w[i] + alpha*sum
	movsd	%xmm3, (%rcx,%rax,8)

	addq	$1, %rax
	jmp	.Lp4_loop_i
.Lp4_done:

# ========================================================================
# Epilogue: Restore registers
# ========================================================================
	# Pop callee-saved registers
	addq	$40, %rsp		# Skip the 5 pushed registers (40 bytes)
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	# Wait, the stack was:
	# RBP
	# [64 bytes allocated by subq]
	# RBX, R12, R13, R14, R15 (pushed)
	
	# Let's re-trace the stack:
	# 1. pushq %rbp
	# 2. movq %rsp, %rbp
	# 3. subq $64, %rsp
	# 4. pushq %rbx   -> RSP-8
	# 5. pushq %r12   -> RSP-16
	# 6. pushq %r13   -> RSP-24
	# 7. pushq %r14   -> RSP-32
	# 8. pushq %r15   -> RSP-40
	
	# To restore:
	# addq $40, %rsp  -> RSP now points to saved RBX
	# popq %r15
	# popq %r14
	# popq %r13
	# popq %r12
	# popq %rbx
	
	# This is incorrect order for pop if we just add.
	# If we use pop, it pops from the top (lowest address).
	# Stack top (lowest address) has R15.
	# So:
	# popq %r15
	# popq %r14
	# popq %r13
	# popq %r12
	# popq %rbx
	# This restores the registers.
	# And RSP is now back to the value after `subq $64, %rsp`.
	# We need to add 64 to RSP to go back to RBP.
	
	# Let's redo the epilogue properly.
	
	# Current RSP is at the start of the 64-byte block (after the pops).
	# RSP = RBP - 64.
	# We need to pop RBP.
	# So:
	# addq $64, %rsp
	# popq %rbp
	# ret

	# Let's check the previous code's epilogue.
	# It did:
	# addq $56, %rsp
	# popq %r15
	# ...
	# This was based on a different stack layout.
	
	# My current stack:
	# Entry RSP
	# Push RBP (RSP = Entry - 8)
	# RBP = RSP
	# Sub 64 (RSP = RBP - 64)
	# Push RBX (RSP = RBP - 72)
	# Push R12 (RSP = RBP - 80)
	# Push R13 (RSP = RBP - 88)
	# Push R14 (RSP = RBP - 96)
	# Push R15 (RSP = RBP - 104)
	
	# To restore:
	# Pop R15 (RSP = RBP - 96)
	# Pop R14 (RSP = RBP - 88)
	# Pop R13 (RSP = RBP - 80)
	# Pop R12 (RSP = RBP - 72)
	# Pop RBX (RSP = RBP - 64)
	# Now RSP = RBP - 64.
	# Add 64 to RSP (RSP = RBP)
	# Pop RBP (RSP = Entry)
	# Ret

	# Let's implement this.
	
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	addq	$64, %rsp
	popq	%rbp
	ret

	.size gemver, .-gemver
