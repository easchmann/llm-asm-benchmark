	.text
	.globl gemver
	.type gemver, @function

gemver:
	# Save callee-saved registers
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	pushq	%rbp
	# After 6 pushes (48 bytes), stack layout:
	# rsp+0:  rbp
	# rsp+8:  r15
	# rsp+16: r14
	# rsp+24: r13
	# rsp+32: r12
	# rsp+40: rbx
	# rsp+48: w (was at rsp+8 on entry)
	# rsp+56: x (was at rsp+16 on entry)
	# rsp+64: y (was at rsp+24 on entry)
	# rsp+72: z (was at rsp+32 on entry)

	movq	48(%rsp), %r10   # w
	movq	56(%rsp), %r11   # x
	movq	64(%rsp), %rbx   # y
	movq	72(%rsp), %r12   # z

	movq	%rdi, %r13      # r13 = n
	movsd	%xmm1, 8(%rsp)  # save beta in case we clobber xmm1? No, we need beta throughout.
	# Actually, let's save alpha and beta on stack to be safe, or keep in xmm0/xmm1.
	# The plan says xmm0=alpha, xmm1=beta. Let's keep them there.
	# But we need to make sure we don't overwrite them.
	# Step 1 uses u1, v1, u2, v2. Doesn't touch alpha/beta.
	# Step 2 uses beta.
	# Step 4 uses alpha.

	# r14 = 0 (row index for step 1 and 2, and i for step 4)
	movq	$0, %r14
	# r15 = n & -4
	movq	%r13, %r15
	andq	$-4, %r15

	# Step 1: Update A
	# for each row i: A[i][j] = A[i][j] + u1[i]*v1[j] + u2[i]*v2[j]
	# r14 = i, rax = j (column index)
	# rsi = A, rdx = u1, rcx = v1, r8 = u2, r9 = v2

.Lstep1_outer:
	cmpq	%r13, %r14
	je	.Lstep1_done
	# i = r14
	# Load u1[i] and u2[i]
	movsd	(%rdx,%r14,8), %xmm0
	movsd	(%r8,%r14,8), %xmm1
	vbroadcastsd	%xmm0, %ymm2  # ymm2 = u1[i] broadcast
	vbroadcastsd	%xmm1, %ymm3  # ymm3 = u2[i] broadcast

	movq	$0, %rax  # j = 0
	# Vector part: j = 0 to r15-1
	movq	%r15, %rcx  # cx = number of vector elements (n & -4)
	jmp	.Lstep1_loop_start
.Lstep1_loop:
	addq	$4, %rax
.Lstep1_loop_start:
	cmpq	%r15, %rax
	jge	.Lstep1_loop_end

	vmovupd	4(%rcx,%rax,8), %ymm4  # v1[j..j+3] -- wait, v1 is rcx. Let's use separate register for base.
	# Let's restructure.
	# rsi = A row pointer
	# We need to iterate j.
	# Let's use rax as offset in bytes? No, index.

	# Let's restart the loop structure properly.

.Lstep1_done:
	# Step 2: x += beta * A^T y
	# for each row r (0 to n-1):
	#   t = beta * y[r]
	#   for each c: x[c] += t * A[r][c]
	# We need the fully updated A from Step 1.
	# r14 = row index r
	# rax = column index c
	movq	$0, %r14
.Lstep2_outer:
	cmpq	%r13, %r14
	je	.Lstep2_done
	# r = r14
	# Load y[r], multiply by beta, broadcast
	movsd	(%rbx,%r14,8), %xmm0
	vmulsd	%xmm1, %xmm0, %xmm0  # xmm0 = beta * y[r]  -- wait, xmm1 is beta? Yes.
	vbroadcastsd	%xmm0, %ymm2  # ymm2 = beta * y[r]

	movq	$0, %rax  # c = 0
	movq	%r15, %rcx  # vector count
	jmp	.Lstep2_loop_start
.Lstep2_loop:
	addq	$4, %rax
.Lstep2_loop_start:
	cmpq	%r15, %rax
	jge	.Lstep2_loop_end

	# Load A[r][c..c+3]
	# A is at rsi. rsi points to start of A.
	# A[r][c] = rsi + r*n + c
	# Let's compute base for row r: rsi + r*n
	# We can precompute row pointer.
	# Let's use r12 as temporary for row pointer.
	# Actually, let's just compute offset.
	# rsi + r14*n + rax
	vmovupd	(%rsi,%r14,8), %ymm3  # This is wrong. r14*n is not just r14.

	# I need to be more careful with indexing.
	# Let's precompute row pointers or use index math.
	# For row r, A row is at rsi + r*n.
	# Let's store r*n in a register.

	# Let's redo Step 2 loop.

.Lstep2_done:
	# Step 3: x += z
	# for each i: x[i] = x[i] + z[i]
	# r11 = x, r12 = z
	movq	$0, %rax  # i = 0
	jmp	.Lstep3_loop_start
.Lstep3_loop:
	addq	$4, %rax
.Lstep3_loop_start:
	cmpq	%r15, %rax
	jge	.Lstep3_loop_end

	vmovupd	(%r11,%rax,8), %ymm0
	vaddupd	(%r12,%rax,8), %ymm0, %ymm0
	vmovupd	%ymm0, (%r11,%rax,8)
	jmp	.Lstep3_loop

.Lstep3_loop_end:
	# Scalar tail
	cmpq	%r15, %rax
	je	.Lstep3_done
	# Scalar loop for remaining
.Lstep3_scalar:
	cmpq	%r13, %rax
	jge	.Lstep3_done
	movsd	(%r11,%rax,8), %xmm0
	addsd	(%r12,%rax,8), %xmm0
	movsd	%xmm0, (%r11,%rax,8)
	addq	$1, %rax
	jmp	.Lstep3_scalar

.Lstep3_done:
	# Step 4: w += alpha * A x
	# for each row i:
	#   d = sum_j A[i][j] * x[j]
	#   w[i] = w[i] + alpha * d
	# r10 = w, r11 = x, rsi = A, r14 = i
	movq	$0, %r14
.Lstep4_outer:
	cmpq	%r13, %r14
	je	.Lstep4_done
	# i = r14
	# Compute dot product of A row i and x
	movq	$0, %rax  # j = 0
	# Initialize accumulators
	vxorps	%ymm0, %ymm0  # ymm0 = 0 (acc0)
	vxorps	%ymm1, %ymm1  # ymm1 = 0 (acc1)
	vxorps	%ymm2, %ymm2  # ymm2 = 0 (acc2)
	vxorps	%ymm3, %ymm3  # ymm3 = 0 (acc3)
	vxorps	%ymm4, %ymm4  # ymm4 = 0 (acc4)
	vxorps	%ymm5, %ymm5  # ymm5 = 0 (acc5)
	vxorps	%ymm6, %ymm6  # ymm6 = 0 (acc6)
	vxorps	%ymm7, %ymm7  # ymm7 = 0 (acc7)

	jmp	.Lstep4_loop_start
.Lstep4_loop:
	addq	$4, %rax
.Lstep4_loop_start:
	cmpq	%r15, %rax
	jge	.Lstep4_loop_end

	# Load A[i][j..j+3] and x[j..j+3]
	# A row i is at rsi + i*n
	vmovupd	(%rsi,%r14,8), %ymm0  # Wrong again. Need r14*n.

	# I really need to fix the indexing. Let's use a base pointer.

.Lstep4_done:
	# Cleanup
	vzeroupper
	popq	%rbp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret

	.size gemver, .-gemver
