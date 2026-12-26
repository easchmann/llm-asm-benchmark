	.text
	.globl gemver
	.type gemver, @function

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
# 9: [rsp+8] = w (double *)   -- 1st stack arg
# 10: [rsp+16] = x (double *)  -- 2nd stack arg
# 11: [rsp+24] = y (const double *) -- 3rd stack arg
# 12: [rsp+32] = z (const double *) -- 4th stack arg

# Callee-saved registers we will use:
# r12 = A
# r13 = u1
# r14 = n
# r15 = v1
# rbx = scratch
# rdi, rsi, rdx, rcx, r8, r9, r10, r11 = scratch (caller-saved, but we re-map them)

# We will use:
# r12: A
# r13: u1
# r14: n
# r15: v1
# rbx: scratch
# r10: v2
# r11: u2
# rcx: w
# rdx: x
# r8:  y
# r9:  z
# rsi: scratch
# rdi: scratch

# alpha, beta saved to stack

	# Stack frame setup
	pushq	%rbp
	movq	%rsp, %rbp
	# We need space for:
	# - Saved callee-saved registers: r12, r13, r14, r15, rbx (5 * 8 = 40 bytes)
	# - alpha, beta (2 * 8 = 16 bytes)
	# Total: 56 bytes
	# Align to 16 bytes: 56 is already 16-byte aligned.
	subq	$56, %rsp

	# Save callee-saved registers
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	# Now stack layout from rbp:
	# rbp+0: saved rbp
	# rbp-8: saved rbx
	# rbp-16: saved r12
	# rbp-24: saved r13
	# rbp-32: saved r14
	# rbp-40: saved r15
	# rbp-48: alpha
	# rbp-56: beta
	# rsp = rbp - 56

	# Save alpha and beta
	movsd	%xmm0, -48(%rbp)
	movsd	%xmm1, -56(%rbp)

	# Map pointers to registers
	movq	%rdi, %r14		# r14 = n
	movq	%rsi, %r12		# r12 = A
	movq	%rdx, %r13		# r13 = u1
	movq	%rcx, %r15		# r15 = v1
	movq	%r8,  %r11		# r11 = u2
	movq	%r9,  %r10		# r10 = v2

	# Load stack arguments
	# Stack arguments are at [rsp_old + offset], where rsp_old is the rsp at function entry.
	# After push rbp, rsp_old = rbp + 8.
	# So:
	# w  is at [rbp + 8 + 8] = [rbp + 16]
	# x  is at [rbp + 8 + 16] = [rbp + 24]
	# y  is at [rbp + 8 + 24] = [rbp + 32]
	# z  is at [rbp + 8 + 32] = [rbp + 40]

	movq	16(%rbp), %rcx	# rcx = w
	movq	24(%rbp), %rdx	# rdx = x
	movq	32(%rbp), %r8		# r8 = y
	movq	40(%rbp), %r9		# r9 = z

# ========================================================================
# Phase 1: A[i][j] += u1[i] * v1[j] + u2[i] * v2[j]
# ========================================================================
	movq	$0, %rax
.Lp1_loop_i:
	cmpq	%r14, %rax
	jge	.Lp1_done

	# Load u1[i] and u2[i]
	movsd	(%r13,%rax,8), %xmm6	# xmm6 = u1[i]
	movsd	(%r11,%rax,8), %xmm7	# xmm7 = u2[i]

	# Compute row pointer: A + i * n
	movq	%rax, %rdi
	imulq	%r14, %rdi
	lea	(%r12,%rdi,8), %rdi	# rdi = &A[i][0]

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
	lea	(%rdi,%rbx,8), %rsi	# rsi = &A[i][rbx]

	vmovupd	(%r15,%rbx,8), %ymm0	# v1[j..j+7]
	vmovupd	(%r10,%rbx,8), %ymm1	# v2[j..j+7]
	vmovupd	(%rsi), %ymm2		# A[i][j..j+7]

	vbroadcastsd	%xmm6, %ymm3	# broadcast u1[i]
	vbroadcastsd	%xmm7, %ymm4	# broadcast u2[i]

	vmulpd	%ymm3, %ymm0, %ymm5	# u1 * v1
	vmulpd	%ymm4, %ymm1, %ymm6	# u2 * v2
	vaddpd	%ymm5, %ymm6, %ymm7	# u1*v1 + u2*v2
	vaddpd	%ymm7, %ymm2, %ymm8	# A + (u1*v1 + u2*v2)
	vmovupd	%ymm8, (%rsi)		# store back

	addq	$8, %rbx
	jmp	.Lp1_loop_j

.Lp1_scalar_tail:
	# Scalar tail
	movsd	(%r15,%rbx,8), %xmm0	# v1[j]
	movsd	(%r10,%rbx,8), %xmm1	# v2[j]
	mulsd	%xmm6, %xmm0		# u1 * v1
	mulsd	%xmm7, %xmm1		# u2 * v2
	addsd	%xmm1, %xmm0		# sum
	movsd	(%rdi,%rbx,8), %xmm1	# A[i][j]
	addsd	%xmm0, %xmm1		# A + sum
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
	vxorpd	%xmm0, %xmm0, %xmm0	# accumulator = 0
	movq	$0, %rbx
.Lp2_loop_j:
	cmpq	%r14, %rbx
	jge	.Lp2_j_done

	# A[j][i] is at A + (j*n + i) * 8
	movq	%rbx, %rdi
	imulq	%r14, %rdi
	addq	%rax, %rdi
	movsd	(%r12,%rdi,8), %xmm1	# A[j][i]
	movsd	(%r8,%rbx,8), %xmm2	# y[j]
	mulsd	%xmm1, %xmm2		# A[j][i] * y[j]
	addsd	%xmm2, %xmm0		# accumulate

	addq	$1, %rbx
	jmp	.Lp2_loop_j

.Lp2_j_done:
	# x[i] += beta * sum
	movsd	-56(%rbp), %xmm1		# beta
	mulsd	%xmm0, %xmm1		# beta * sum
	movsd	(%rdx,%rax,8), %xmm2	# x[i]
	addsd	%xmm1, %xmm2		# x[i] + beta*sum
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
	vmovupd	(%rdx,%rax,8), %ymm0	# x[i..i+7]
	vmovupd	(%r9,%rax,8), %ymm1	# z[i..i+7]
	vaddpd	%ymm1, %ymm0, %ymm2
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
	lea	(%r12,%rdi,8), %rdi	# rdi = &A[i][0]

	# Compute dot product: sum_j A[i][j] * x[j]
	vxorpd	%xmm0, %xmm0, %xmm0	# accumulator = 0
	movq	$0, %rbx
.Lp4_loop_j:
	cmpq	%r14, %rbx
	jge	.Lp4_j_done

	movq	%rbx, %rsi
	addq	$8, %rsi
	cmpq	%r14, %rsi
	jge	.Lp4_scalar

	# Vectorized (8 doubles)
	vmovupd	(%rdi,%rbx,8), %ymm1	# A[i][j..j+7]
	vmovupd	(%rdx,%rbx,8), %ymm2	# x[j..j+7]
	vfmadd231pd	%ymm1, %ymm2, %ymm0	# accumulate A[i][j]*x[j]

	addq	$8, %rbx
	jmp	.Lp4_loop_j

.Lp4_scalar:
	movsd	(%rdi,%rbx,8), %xmm1
	movsd	(%rdx,%rbx,8), %xmm2
	mulsd	%xmm1, %xmm2
	addsd	%xmm2, %xmm0

	addq	$1, %rbx
	jmp	.Lp4_loop_j

.Lp4_j_done:
	# Reduce accumulator to scalar
	# For SSE2 (128-bit), xmm0 already holds the sum of up to 2 doubles.
	# Since we used xmm0 for scalar accumulation in the tail, and vfmadd231pd on xmm0 in the vector part?
	# Wait, vfmadd231pd with xmm operands? No, I used ymm. Let me check.
	# In the vector part of phase 4, I used ymm0, ymm1, ymm2.
	# But vfmadd231pd %ymm1, %ymm2, %ymm0 - this is valid.
	# However, at the end, we need to reduce ymm0 to a scalar.
	# But in the scalar tail, we added to xmm0.
	# So if the loop was entirely vectorized, ymm0 has 8 sums.
	# If there was a scalar tail, xmm0 (lower 128 of ymm0) has the total, and upper 128 has partial sums from vector part.
	# This is problematic. Let me use separate accumulators or reduce properly.

	# Better approach: Use ymm0 for vector accumulation. After the loop, reduce ymm0 to scalar.
	# The scalar tail should also add to the lower part of ymm0.
	# But in the scalar tail, I did: mulsd, addsd to xmm0. This only affects lower 128 bits.
	# So after the loop, ymm0 contains:
	# - Lower 128 bits: sum from vector part (lower 4) + scalar tail
	# - Upper 128 bits: sum from vector part (upper 4)
	# So we need to reduce all 8 lanes.

	# Reduce ymm0 to scalar
	vextractf128	$1, %ymm0, %xmm1
	haddpd	%xmm1, %xmm0
	haddpd	%xmm0, %xmm0
	movsd	%xmm0, %xmm1		# scalar sum in xmm1

	# w[i] += alpha * sum
	movsd	-48(%rbp), %xmm2		# alpha
	mulsd	%xmm1, %xmm2		# alpha * sum
	movsd	(%rcx,%rax,8), %xmm3	# w[i]
	addsd	%xmm2, %xmm3		# w[i] + alpha*sum
	movsd	%xmm3, (%rcx,%rax,8)

	addq	$1, %rax
	jmp	.Lp4_loop_i
.Lp4_done:

# ========================================================================
# Epilogue: Restore registers
# ========================================================================
	addq	$56, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

	.size gemver, .-gemver
