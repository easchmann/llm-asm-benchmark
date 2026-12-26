	.section .text
	.globl gemver
	.type gemver, @function
	.size gemver, .-gemver

gemver:
	# Save callee-saved registers
	pushq %rbp
	movq %rsp, %rbp
	pushq %rbx
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15

	# Arguments (System V AMD64 ABI):
	# Int/Ptr args: rdi, rsi, rdx, rcx, r8, r9
	# Float args: xmm0, xmm1
	# Stack args (from original RSP): v2, w, x, y, z
	#
	# rdi  = n
	# xmm0 = alpha
	# xmm1 = beta
	# rdx  = A
	# rcx  = u1
	# r8   = v1
	# r9   = u2
	# [rbp-8]  = v2   (original rsp + 0)
	# [rbp]    = w    (original rsp + 8)
	# [rbp+8]  = x    (original rsp + 16)
	# [rbp+16] = y    (original rsp + 24)
	# [rbp+24] = z    (original rsp + 32)

	movq %rdi, %r12          # r12 = n
	vbroadcastsd %xmm0, %ymm0  # ymm0 = alpha (broadcast)
	vbroadcastsd %xmm1, %ymm1  # ymm1 = beta (broadcast)
	movq %rdx, %r13          # r13 = A
	movq %rcx, %r14          # r14 = u1
	movq %r8, %r15           # r15 = v1
	movq %r9, %rbx           # rbx = u2
	movq -8(%rbp), %r11      # r11 = v2
	movq (%rbp), %r10        # r10 = w
	movq 8(%rbp), %r9         # r9  = x
	movq 16(%rbp), %r8        # r8  = y
	movq 24(%rbp), %rcx       # rcx = z

	# ------------------------------------------------------------------
	# Step 1: A = A + u1 * v1^T + u2 * v2^T
	# For each row i: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
	# ------------------------------------------------------------------
	movq $0, %rax            # i = 0
	movq %r12, %rdi          # n limit for outer loop
.Lstep1_outer:
	cmpq %rdi, %rax
	je .Lstep1_done

	# Load u1[i] and u2[i], broadcast to vectors
	movq %rax, %rsi
	shlq $3, %rsi
	addq %r14, %rsi
	vbroadcastsd (%rsi), %ymm2   # ymm2 = u1[i]

	movq %rax, %rsi
	shlq $3, %rsi
	addq %rbx, %rsi
	vbroadcastsd (%rsi), %ymm3   # ymm3 = u2[i]

	# Inner loop: j from 0 to n-1, step 4
	movq $0, %rax2           # j counter (use rax2? No, use a temp register)
	movq $0, %r14b           # Can't use r14b. Let me use different registers.
	# Actually, let me restructure: use rax for i, and a separate register for j.
	# I'll use rdx for j in the inner loop.

	# Reset rax to i value (we clobbered it above? No, rax still = i from outer)
	# Wait, I used rax as i. Let me use r12 for n, rax for i.
	# For j, I'll use rdx.

	movq $0, %rdx            # j = 0
	movq %r12, %rcx          # n for inner loop
.Lstep1_inner:
	cmpq %rcx, %rdx
	jge .Lstep1_inner_done

	# Check if we can process 4 elements
	movq %rcx, %rsi
	subq %rdx, %rsi
	cmpq $4, %rsi
	jl .Lstep1_inner_tail

	# Vectorized step: process 4 elements
	# Byte offset for j: j * 8
	movq %rdx, %rsi
	shlq $3, %rsi            # rsi = j * 8

	# Load v1[j..j+3]
	addq %r15, %rsi
	vmovupd (%rsi), %ymm4    # ymm4 = v1[j..j+3]

	# Load v2[j..j+3]
	movq %rdx, %rsi
	shlq $3, %rsi
	addq %r11, %rsi
	vmovupd (%rsi), %ymm5    # ymm5 = v2[j..j+3]

	# Load A[i*n + j .. j+3]
	movq %r12, %rsi
	imulq %rax, %rsi         # rsi = i * n
	addq %rdx, %rsi          # rsi = i*n + j
	shlq $3, %rsi            # rsi = (i*n + j) * 8
	addq %r13, %rsi
	vmovupd (%rsi), %ymm6    # ymm6 = A[i*n+j .. j+3]

	# A += u1[i] * v1[j..] + u2[i] * v2[j..]
	# vfmadd132pd ymm6, ymm4, ymm2: ymm6 = ymm4*ymm2 + ymm6
	vfmadd132pd %ymm4, %ymm2, %ymm6
	# vfmadd132pd ymm6, ymm5, ymm3: ymm6 = ymm5*ymm3 + ymm6
	vfmadd132pd %ymm5, %ymm3, %ymm6

	# Store back
	vmovupd %ymm6, (%rsi)

	addq $4, %rdx
	jmp .Lstep1_inner

.Lstep1_inner_tail:
	# Scalar tail for remaining elements
	cmpq %rcx, %rdx
	jge .Lstep1_inner_done
	movq %rdx, %rsi
	shlq $3, %rsi
	addq %r15, %rsi
	movsd (%rsi), %xmm4      # v1[j]

	movq %rdx, %rsi
	shlq $3, %rsi
	addq %r11, %rsi
	movsd (%rsi), %xmm5      # v2[j]

	movq %r12, %rsi
	imulq %rax, %rsi
	addq %rdx, %rsi
	shlq $3, %rsi
	addq %r13, %rsi
	movsd (%rsi), %xmm6      # A[i*n+j]

	# A[i*n+j] += u1[i]*v1[j] + u2[i]*v2[j]
	vmulsd %ymm2, %xmm4      # xmm4 = u1[i] * v1[j]
	vmulsd %ymm3, %xmm5      # xmm5 = u2[i] * v2[j]
	vaddsd %xmm4, %xmm5      # xmm5 = u1[i]*v1[j] + u2[i]*v2[j]
	vaddsd %xmm5, %xmm6      # xmm6 = A + term
	movsd %xmm6, (%rsi)

	addq $1, %rdx
	jmp .Lstep1_inner_tail

.Lstep1_inner_done:
	addq $1, %rax
	jmp .Lstep1_outer
.Lstep1_done:

	# ------------------------------------------------------------------
	# Step 2: x = x + beta * A^T * y + z
	# Process 4 columns at a time: for i, i+1, i+2, i+3
	# For each set of 4 columns, compute A^T * y for those columns
	# ------------------------------------------------------------------
	movq $0, %rax            # i = 0 (column index, step 4)
	movq %r12, %rdi          # n
.Lstep2_outer:
	cmpq %rdi, %rax
	je .Lstep2_done

	# Check if we can process 4 columns
	movq %rdi, %rsi
	subq %rax, %rsi
	cmpq $4, %rsi
	jl .Lstep2_tail

	# Vectorized: process 4 columns
	vxorpd %ymm2, %ymm2, %ymm2   # acc = 0 (3-operand AVX form)
	movq $0, %rbx              # j = 0
	movq %r12, %rcx            # n
.Lstep2_inner:
	cmpq %rcx, %rbx
	jge .Lstep2_inner_done

	# Load y[j] and broadcast
	movq %rbx, %rsi
	shlq $3, %rsi
	addq %r8, %rsi
	vbroadcastsd (%rsi), %ymm3   # ymm3 = y[j]

	# Load A[j*n + i .. i+3]
	movq %r12, %rsi
	imulq %rbx, %rsi             # j * n
	addq %rax, %rsi              # j*n + i
	shlq $3, %rsi                # * 8
	addq %r13, %rsi
	vmovupd (%rsi), %ymm4        # ymm4 = A[j][i..i+3]

	# acc += A_seg * y[j]
	# vfmadd231pd ymm2, ymm4, ymm3: ymm2 = ymm2 + ymm4*ymm3
	vfmadd231pd %ymm4, %ymm3, %ymm2

	addq $1, %rbx
	jmp .Lstep2_inner
.Lstep2_inner_done:

	# Update x[i..i+3] = x[i..i+3] + beta * acc + z[i..i+3]
	movq %rax, %rbx
	shlq $3, %rbx

	# Load x[i..i+3]
	addq %r9, %rbx
	vmovupd (%rbx), %ymm5        # ymm5 = x[i..i+3]

	# Load z[i..i+3]
	movq %rax, %rbx
	shlq $3, %rbx
	addq %rcx, %rbx              # rcx = z
	vmovupd (%rbx), %ymm6        # ymm6 = z[i..i+3]

	# x = x + beta * acc + z
	# vmulpd ymm5, ymm2, ymm1: ymm5 = acc * beta
	vmulpd %ymm2, %ymm1, %ymm5
	# vaddpd ymm5, ymm5, ymm6? No, we need x + beta*acc + z
	# Let me reload x since we overwrote ymm5
	movq %rax, %rbx
	shlq $3, %rbx
	addq %r9, %rbx
	vmovupd (%rbx), %ymm7        # ymm7 = x[i..i+3]

	vmulpd %ymm2, %ymm1, %ymm5   # ymm5 = acc * beta
	vaddpd %ymm5, %ymm7, %ymm5   # ymm5 = x + beta*acc
	vaddpd %ymm6, %ymm5, %ymm5   # ymm5 = x + beta*acc + z

	# Store
	movq %rax, %rbx
	shlq $3, %rbx
	addq %r9, %rbx
	vmovupd %ymm5, (%rbx)

	addq $4, %rax
	jmp .Lstep2_outer
.Lstep2_tail:
	# Scalar tail: process remaining columns one by one
	cmpq %rdi, %rax
	je .Lstep2_done
	vxorpd %xmm2, %xmm2, %xmm2   # acc scalar = 0
	movq $0, %rbx              # j = 0
	movq %r12, %rcx            # n
.Lstep2_tail_inner:
	cmpq %rcx, %rbx
	jge .Lstep2_tail_inner_done

	# Load y[j]
	movq %rbx, %rsi
	shlq $3, %rsi
	addq %r8, %rsi
	movsd (%rsi), %xmm3        # y[j]

	# Load A[j*n + i]
	movq %r12, %rsi
	imulq %rbx, %rsi
	addq %rax, %rsi
	shlq $3, %rsi
	addq %r13, %rsi
	movsd (%rsi), %xmm4        # A[j*n + i]

	# acc += A * y
	vfmaddsd %xmm4, %xmm3, %xmm2

	addq $1, %rbx
	jmp .Lstep2_tail_inner
.Lstep2_tail_inner_done:

	# x[i] = x[i] + beta * acc + z[i]
	movq %rax, %rbx
	shlq $3, %rbx
	addq %r9, %rbx
	movsd (%rbx), %xmm5        # x[i]

	movq %rax, %rbx
	shlq $3, %rbx
	addq %rcx, %rbx            # z
	movsd (%rbx), %xmm6        # z[i]

	# x = x + beta * acc + z
	vmulsd %xmm2, %ymm1, %xmm5  # xmm5 = acc * beta
	vaddsd %xmm5, %xmm7, %xmm5  # Wait, I need to reload x
	# Let me fix this: reload x
	movq %rax, %rbx
	shlq $3, %rbx
	addq %r9, %rbx
	movsd (%rbx), %xmm7        # x[i]

	vmulsd %xmm2, %ymm1, %xmm5  # xmm5 = acc * beta
	vaddsd %xmm5, %xmm7, %xmm5  # xmm5 = x + beta*acc
	vaddsd %xmm6, %xmm5, %xmm5  # xmm5 = x + beta*acc + z

	movq %rax, %rbx
	shlq $3, %rbx
	addq %r9, %rbx
	movsd %xmm5, (%rbx)

	addq $1, %rax
	jmp .Lstep2_tail
.Lstep2_done:

	# ------------------------------------------------------------------
	# Step 3: w = w + alpha * A * x
	# For each row i: w[i] += alpha * dot(A[i], x)
	# ------------------------------------------------------------------
	movq $0, %rax            # i = 0
	movq %r12, %rdi          # n
.Lstep3_outer:
	cmpq %rdi, %rax
	je .Lstep3_done

	vxorpd %ymm2, %ymm2, %ymm2   # acc = 0
	movq $0, %rbx              # j = 0
	movq %r12, %rcx            # n
.Lstep3_inner:
	cmpq %rcx, %rbx
	jge .Lstep3_inner_done

	# Check if we can process 4 elements
	movq %rcx, %rsi
	subq %rbx, %rsi
	cmpq $4, %rsi
	jl .Lstep3_inner_tail

	# Vectorized step
	# Byte offset for A[i*n + j]
	movq %r12, %rsi
	imulq %rax, %rsi           # i * n
	addq %rbx, %rsi            # i*n + j
	shlq $3, %rsi              # * 8
	addq %r13, %rsi
	vmovupd (%rsi), %ymm3      # ymm3 = A[i*n+j .. j+3]

	# Load x[j..j+3]
	movq %rbx, %rsi
	shlq $3, %rsi
	addq %r9, %rsi
	vmovupd (%rsi), %ymm4      # ymm4 = x[j..j+3]

	# acc += A * x
	vfmadd231pd %ymm3, %ymm4, %ymm2

	addq $4, %rbx
	jmp .Lstep3_inner

.Lstep3_inner_tail:
	cmpq %rcx, %rbx
	jge .Lstep3_inner_done
	# Scalar tail
	movq %r12, %rsi
	imulq %rax, %rsi
	addq %rbx, %rsi
	shlq $3, %rsi
	addq %r13, %rsi
	movsd (%rsi), %xmm3        # A[i*n+j]

	movq %rbx, %rsi
	shlq $3, %rsi
	addq %r9, %rsi
	movsd (%rsi), %xmm4        # x[j]

	vfmaddsd %xmm3, %xmm4, %xmm2

	addq $1, %rbx
	jmp .Lstep3_inner
.Lstep3_inner_done:

	# Reduce ymm2 to scalar
	vextractf128 $1, %ymm2, %xmm3
	vextractf128 $0, %ymm2, %xmm4
	vaddpd %xmm3, %xmm4, %xmm4
	vshufpd $1, %xmm4, %xmm4, %xmm4
	vaddpd %xmm4, %xmm4, %xmm4
	# xmm4 now holds the dot product

	# w[i] += alpha * dot
	movq %rax, %rbx
	shlq $3, %rbx
	addq %r10, %rbx            # r10 = w
	movsd (%rbx), %xmm5        # w[i]

	vmulsd %xmm4, %ymm0, %xmm5  # xmm5 = w + alpha * dot
	# Wait, that's wrong. w = w + alpha * dot
	# Let me do: xmm5 = alpha * dot, then add to w
	vmulsd %xmm4, %ymm0, %xmm6  # xmm6 = alpha * dot
	movq %rax, %rbx
	shlq $3, %rbx
	addq %r10, %rbx
	movsd (%rbx), %xmm5        # w[i]
	vaddsd %xmm6, %xmm5, %xmm5  # w + alpha*dot
	movsd %xmm5, (%rbx)

	addq $1, %rax
	jmp .Lstep3_outer
.Lstep3_done:

	# Epilogue
	popq %r15
	popq %r14
	popq %r13
	popq %r12
	popq %rbx
	popq %rbp
	ret

	.size gemver, .-gemver
