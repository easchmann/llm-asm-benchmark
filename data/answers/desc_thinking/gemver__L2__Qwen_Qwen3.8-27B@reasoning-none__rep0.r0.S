	.text
	.globl gemver
	.type gemver, @function
	.align 16

gemver:
	# Entry state:
	# %rdi = n
	# %xmm0 = alpha
	# %xmm1 = beta
	# %rsi = A
	# %rdx = u1
	# %rcx = v1
	# %r8  = u2
	# %r9  = v2
	# %r10 = w
	# 0(%rsp)   = x
	# 8(%rsp)   = y
	# 16(%rsp)  = z

	# Prologue: save callee-saved registers
	pushq   %rbp
	movq    %rsp, %rbp
	pushq   %rbx
	pushq   %r12
	pushq   %r13
	pushq   %r14
	pushq   %r15

	# Now stack layout (from current %rsp):
	# 0(%rsp)  = r15 saved
	# 8(%rsp)  = r14 saved
	# 16(%rsp) = r13 saved
	# 24(%rsp) = r12 saved
	# 32(%rsp) = rbx saved
	# 40(%rsp) = rbp saved
	# 48(%rsp) = x  (original stack arg 1)
	# 56(%rsp) = y  (original stack arg 2)
	# 64(%rsp) = z  (original stack arg 3)

	# Load stack args into callee-saved regs
	movq    48(%rsp), %r14		# x
	movq    56(%rsp), %r12		# y
	movq    64(%rsp), %r13		# z

	# Save alpha and beta to memory (we'll need them later)
	# Use a small area on stack. Let's use offset -8 and -16 from rbp? No, let's just use fixed offsets.
	# Let me allocate space: push 16 bytes for alpha and beta
	pushq   %rax
	pushq   %rax
	# Now:
	# 0(%rsp)  = rax saved (for beta)
	# 8(%rsp)  = rax saved (for alpha)
	# 16(%rsp) = r15
	# ...
	# Let's store alpha and beta
	movsd   %xmm0, 8(%rsp)		# save alpha
	movsd   %xmm1, 0(%rsp)		# save beta

	# Now let's proceed.
	# %rdi = n
	# %rsi = A
	# %rdx = u1
	# %rcx = v1
	# %r8  = u2
	# %r9  = v2
	# %r10 = w
	# %r14 = x
	# %r12 = y
	# %r13 = z

	# Step 1: A = A + u1*v1^T + u2*v2^T
	# For each i in 0..n-1:
	#   For each j in 0..n-1:
	#     A[i*n+j] += u1[i]*v1[j] + u2[i]*v2[j]
	#
	# We can vectorize over j using SSE2 (2 doubles per 128-bit register) or AVX (4 doubles).
	# Let's use SSE2 for portability, processing 2 doubles at a time.

	# n in %rdi
	movq    %rdi, %r15		# n in r15

	# Outer loop: i = 0 to n-1
	# We'll iterate i from 0 to n-1
	movq    $0, %rbx			# i counter

.Louter_loop1:
	cmpq    %r15, %rbx
	jge     .Lstep1_done

	# i is in %rbx
	# Base pointers for this row:
	# A[i*n] = A + i*n
	# u1[i]  = u1 + i*8
	# u2[i]  = u2 + i*8

	movq    %rsi, %r11		# r11 = A base
	imulq   %r15, %rbx
	addq    %rsi, %r11		# r11 = A + i*n  -- wait, we need A + i*n where i is rbx
	# Actually: row_ptr = A + i * n
	# i is in %rbx, n is in %r15
	movq    %rbx, %rax
	imulq   %r15, %rax
	addq    %rsi, %rax		# rax = A + i*n

	# Load u1[i] and u2[i]
	movsd   0(%rdx, %rbx, 8), %xmm5		# u1[i]
	movsd   0(%r8, %rbx, 8), %xmm6		# u2[i]

	# Now inner loop over j: A[i*n + j] += u1[i]*v1[j] + u2[i]*v2[j]
	# j from 0 to n-1, process 2 at a time with SSE2

	movq    $0, %r11		# j = 0

.Linner_loop1:
	cmpq    %r15, %r11
	jge     .Linner_loop1_done

	# Load v1[j], v1[j+1] if possible, and v2[j], v2[j+1]
	# Process 2 doubles at a time
	# j is even in our scheme, so we can do aligned or unaligned loads
	movupd  0(%rcx, %r11, 8), %xmm2		# v1[j], v1[j+1]
	movupd  0(%r9, %r11, 8), %xmm3		# v2[j], v2[j+1]

	# Compute u1[i]*v1[j..j+1] + u2[i]*v2[j..j+1]
	mulpd   %xmm5, %xmm2			# xmm2 = u1[i]*v1[j..j+1]
	mulpd   %xmm6, %xmm3			# xmm3 = u2[i]*v2[j..j+1]
	addpd   %xmm3, %xmm2			# xmm2 = sum

	# Load A[i*n+j], A[i*n+j+1]
	movupd  0(%rax, %r11, 8), %xmm4		# A[i*n+j..j+1]
	addpd   %xmm2, %xmm4			# A += product
	movupd  %xmm4, 0(%rax, %r11, 8)		# store back

	addq    $2, %r11
	jmp     .Linner_loop1

.Linner_loop1_done:
	addq    $1, %rbx		# i++
	jmp     .Louter_loop1

.Lstep1_done:
	# Step 2: x = x + beta * A^T * y + z
	# x[i] = x[i] + beta * sum_{j=0}^{n-1} A[j*n+i] * y[j] + z[i]
	# Note: A^T[i,j] = A[j*n+i], so (A^T * y)[i] = sum_j A[j*n+i]*y[j]
	#
	# For each i:
	#   dot = 0
	#   for j = 0 to n-1:
	#     dot += A[j*n + i] * y[j]
	#   x[i] += beta * dot + z[i]
	#
	# This is a matrix-vector multiply with transpose.
	# We can vectorize over i: compute multiple i values simultaneously.
	# For a fixed j, A[j*n + i] for i=0,1 are in A[j*n + 0..1].
	# So we can load y[j] and multiply with A[j*n + i_vec].

	# Let's vectorize over i, processing 2 at a time.
	# for i_vec = 0, 2, 4, ..., n-2 (or n-1):
	#   dot_vec = [0, 0]
	#   for j = 0 to n-1:
	#     load A[j*n + i_vec .. i_vec+1]
	#     load y[j]
	#     broadcast y[j] and multiply
	#     add to dot_vec
	#   x[i_vec..i_vec+1] += beta * dot_vec + z[i_vec..i_vec+1]

	# Let's use SSE2, 2 doubles per iteration.

	movq    %r15, %rbx		# i_vec = 0

.Lstep2_outer:
	cmpq    %r15, %rbx
	jge     .Lstep2_done

	# Initialize dot = [0, 0]
	movupd  (%rip), %xmm2		# -- wait, just set to zero
	movapd  .LC0, %xmm2			# [0.0, 0.0] -- or just xor

	xorpd   %xmm2, %xmm2		# dot = [0, 0]

	# j loop
	movq    $0, %r11		# j = 0

.Lstep2_inner:
	cmpq    %r15, %r11
	jge     .Lstep2_inner_done

	# Load A[j*n + i_vec .. i_vec+1]
	# offset = j*n + i_vec
	movq    %r11, %rax
	imulq   %r15, %rax
	addq    %rbx, %rax		# rax = j*n + i_vec
	movupd  0(%rsi, %rax, 8), %xmm3		# A[j*n+i_vec .. i_vec+1]

	# Load y[j]
	movsd   0(%r12, %r11, 8), %xmm4		# y[j]
	movhlps %xmm4, %xmm5			# high = y[j], low = y[j] -- need to broadcast
	# Better: use unpcklpd to broadcast
	movsd   0(%r12, %r11, 8), %xmm4		# y[j] in low
	unpcklpd %xmm4, %xmm4			# xmm4 = [y[j], y[j]]

	mulpd   %xmm4, %xmm3			# A_row_elem * y[j]
	addpd   %xmm3, %xmm2			# accumulate

	addq    $1, %r11
	jmp     .Lstep2_inner

.Lstep2_inner_done:
	# Multiply by beta
	# beta is saved at 0(%rsp) -- wait, we saved beta at 0(%rsp) after the extra pushes.
	# Let me check: after pushing rax twice, beta is at 0(%rsp), alpha at 8(%rsp).
	movsd   0(%rsp), %xmm4			# beta
	mulpd   %xmm4, %xmm2			# beta * dot

	# Load x[i_vec..i_vec+1] and z[i_vec..i_vec+1]
	movupd  0(%r14, %rbx, 8), %xmm3		# x[i_vec..i_vec+1]
	addpd   %xmm2, %xmm3			# x += beta*dot
	movupd  0(%r13, %rbx, 8), %xmm4		# z[i_vec..i_vec+1]
	addpd   %xmm4, %xmm3			# x += z
	movupd  %xmm3, 0(%r14, %rbx, 8)		# store x

	addq    $2, %rbx
	jmp     .Lstep2_outer

.Lstep2_done:
	# Step 3: w = w + alpha * A * x
	# w[i] = w[i] + alpha * sum_{j=0}^{n-1} A[i*n+j] * x[j]
	#
	# For each i:
	#   dot = sum_j A[i*n+j] * x[j]
	#   w[i] += alpha * dot
	#
	# Vectorize over i, 2 at a time.
	# For a fixed i_vec (0, 2, 4, ...):
	#   For j = 0 to n-1 (2 at a time):
	#     Load A[i_vec*n + j..j+1]
	#     Load A[(i_vec+1)*n + j..j+1]
	#     Load x[j..j+1]
	#     Compute dot products

	movq    %r15, %rbx		# i_vec = 0

.Lstep3_outer:
	cmpq    %r15, %rbx
	jge     .Lstep3_done

	xorpd   %xmm2, %xmm2		# dot = [0, 0]

	movq    $0, %r11		# j = 0

.Lstep3_inner:
	cmpq    %r15, %r11
	jge     .Lstep3_inner_done

	# We need A[i_vec*n + j..j+1] and A[(i_vec+1)*n + j..j+1]
	# row1 = i_vec, row2 = i_vec+1
	movq    %rbx, %rax
	imulq   %r15, %rax		# rax = i_vec*n
	addq    %r11, %rax		# rax = i_vec*n + j
	movupd  0(%rsi, %rax, 8), %xmm3		# A[i_vec*n + j..j+1]

	addq    %r15, %rax		# rax = (i_vec+1)*n + j
	movupd  0(%rsi, %rax, 8), %xmm4		# A[(i_vec+1)*n + j..j+1]

	# Load x[j..j+1]
	movupd  0(%r14, %r11, 8), %xmm5		# x[j..j+1]

	# Compute: low = A1[j]*x[j] + A1[j+1]*x[j+1]
	#         high = A2[j]*x[j] + A2[j+1]*x[j+1]
	# Using muladd: mulpd then shuffle and add
	mulpd   %xmm5, %xmm3			# xmm3 = A1 * x = [A1[j]*x[j], A1[j+1]*x[j+1]]
	mulpd   %xmm5, %xmm4			# xmm4 = A2 * x = [A2[j]*x[j], A2[j+1]*x[j+1]]
	addpd   %xmm4, %xmm3			# [A1[j]*x[j]+A2[j]*x[j], A1[j+1]*x[j+1]+A2[j+1]*x[j+1]]
	# Shuffle: want [elem0+elem1, elem0+elem1]
	shufpd  $1, %xmm3, %xmm3			# [elem1, elem0]
	addpd   %xmm3, %xmm2			# accumulate into dot

	addq    $2, %r11
	jmp     .Lstep3_inner

.Lstep3_inner_done:
	# Multiply by alpha
	movsd   8(%rsp), %xmm4			# alpha
	mulpd   %xmm4, %xmm2			# alpha * dot

	# Load w[i_vec..i_vec+1]
	movupd  0(%r10, %rbx, 8), %xmm3
	addpd   %xmm2, %xmm3
	movupd  %xmm3, 0(%r10, %rbx, 8)

	addq    $2, %rbx
	jmp     .Lstep3_outer

.Lstep3_done:
	# Epilogue
	addq    $16, %rsp		# pop the two rax pushes
	popq    %r15
	popq    %r14
	popq    %r13
	popq    %r12
	popq    %rbx
	popq    %rbp
	ret

	.align 8
.LC0:
	.long 0
	.long 0
	.size .LC0, 8

	.size gemver, .-gemver
