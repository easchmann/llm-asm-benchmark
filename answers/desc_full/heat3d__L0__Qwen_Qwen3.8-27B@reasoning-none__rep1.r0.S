	.text
	.globl heat3d
	.type heat3d, @function
	.p2align 4

heat3d:
	# Arguments:
	#   %rdi = tsteps
	#   %rsi = n
	#   %rdx = A
	#   %rcx = B

	# Save callee-saved registers
	pushq %rbp
	pushq %rbx
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15
	pushq %r8
	pushq %r9
	pushq %r10

	movq %rdi, %r12  # tsteps
	movq %rsi, %r13  # n
	movq %rdx, %r14  # A
	movq %rcx, %r15  # B

	# Precompute constants
	movsd $.125, %xmm0
	# 0.125 * 6 = 0.75
	# 0.125 * (-2) = -0.25
	# 0.125 * 1 = 0.125
	# Actually, let's just use 0.125 directly
	movsd $.125, %xmm6  # constant 0.125

	# We'll use r8 as a general register
	movq %r13, %r8  # n

	# Precompute n-1 for loop bounds
	leaq -1(%r8), %r9  # n-1

	# Outer loop: for (t = 0; t < tsteps; t++)
.Louter_loop:
	cmpq $0, %r12
	jle .Ldone

	# First pass: compute B from A
	# for i = 1 to n-2
	movq $1, %r10  # i
.Li_loop_1:
	cmpq %r9, %r10
	jge .Lj_loop_2  # if i >= n-1, go to second pass start

	# for j = 1 to n-2
	movq $1, %r11  # j
.Lj_loop_1:
	cmpq %r9, %r11
	jge .Li_loop_1_inc

	# for k = 1 to n-2
	movq $1, %rbx  # k
.Lk_loop_1:
	cmpq %r9, %rbx
	jge .Lj_loop_1_inc

	# Compute AT(B, i, j, k) from A
	# Index for A[i][j][k]: (i*n + j)*n + k
	# Let's compute the base index for A at (i, j, k)
	# idx = (i * n + j) * n + k
	movq %r10, %rax
	imulq %r8, %rax       # rax = i * n
	addq %r11, %rax       # rax = i*n + j
	imulq %r8, %rax       # rax = (i*n+j)*n
	addq %rbx, %rax       # rax = (i*n+j)*n + k

	# Load center: A[i][j][k]
	movsd 0(%r14,%rax), %xmm1

	# Load A[i+1][j][k]: index = ((i+1)*n + j)*n + k = idx + n*n
	# n*n
	movq %r8, %rcx
	imulq %r8, %rcx       # rcx = n*n
	movsd (%r14,%rax,%rcx), %xmm2  # A[i+1][j][k]

	# Load A[i-1][j][k]: index = idx - n*n
	movsd -(%r14,%rax,%rcx), %xmm3  # A[i-1][j][k]

	# Load A[i][j+1][k]: index = idx + n
	movsd (%r14,%rax,%r8), %xmm4  # A[i][j+1][k]

	# Load A[i][j-1][k]: index = idx - 1
	movsd -8(%r14,%rax), %xmm5  # A[i][j-1][k]

	# Load A[i][j][k+1]: index = idx + 1
	movsd 8(%r14,%rax), %xmm7  # A[i][j][k+1]

	# Load A[i][j][k-1]: index = idx - 1 ... wait, that's the same as j-1
	# Actually: idx + 0 = center
	# idx - 1 = A[i][j][k-1]
	# idx + 1 = A[i][j][k+1]
	# So we need to be careful. Let me redo:
	# Center: idx
	# A[i+1][j][k]: idx + n*n
	# A[i-1][j][k]: idx - n*n
	# A[i][j+1][k]: idx + n
	# A[i][j-1][k]: idx - n  ... wait no
	# (i*n + j)*n + k
	# (i*n + (j-1))*n + k = (i*n + j)*n + k - n = idx - n
	# So A[i][j-1][k] is at idx - n
	# A[i][j][k-1] is at idx - 1
	# A[i][j][k+1] is at idx + 1

	# Let me reload properly
	# xmm1 = A[i][j][k] (center) - already loaded
	# A[i+1][j][k] at idx + n*n: loaded into xmm2
	# A[i-1][j][k] at idx - n*n: loaded into xmm3
	# A[i][j+1][k] at idx + n: loaded into xmm4
	# A[i][j-1][k] at idx - n: need to load
	# A[i][j][k-1] at idx - 1: need to load
	# A[i][j][k+1] at idx + 1: need to load

	# xmm4 has A[i][j+1][k] at idx+n - correct
	# Need A[i][j-1][k] at idx-n
	movsd -(%r14,%rax,%r8), %xmm5  # A[i][j-1][k]

	# Need A[i][j][k-1] at idx-1
	movsd -8(%r14,%rax), %xmm7  # A[i][j][k-1]

	# Need A[i][j][k+1] at idx+1
	movsd 8(%r14,%rax), %xmm8  # A[i][j][k+1]

	# Now compute:
	# 0.125 * (A[i+1][j][k] - 2*A[i][j][k] + A[i-1][j][k])
	# + 0.125 * (A[i][j+1][k] - 2*A[i][j][k] + A[i][j-1][k])
	# + 0.125 * (A[i][j][k+1] - 2*A[i][j][k] + A[i][j][k-1])
	# + A[i][j][k]

	# = 0.125*(A[i+1][j][k] + A[i-1][j][k] + A[i][j+1][k] + A[i][j-1][k] + A[i][j][k+1] + A[i][j][k-1])
	#   + A[i][j][k] * (1 - 0.125*2*3)
	# = 0.125*(sum of 6 neighbors) + A[i][j][k] * (1 - 0.75)
	# = 0.125*(sum of 6 neighbors) + 0.25 * A[i][j][k]

	# So: result = 0.125 * (A[i+1][j][k] + A[i-1][j][k] + A[i][j+1][k] + A[i][j-1][k] + A[i][j][k+1] + A[i][j][k-1]) + 0.25 * A[i][j][k]

	# Sum of neighbors:
	addsd %xmm2, %xmm3   # xmm3 = A[i+1][j][k] + A[i-1][j][k]
	addsd %xmm4, %xmm5   # xmm5 = A[i][j+1][k] + A[i][j-1][k]
	addsd %xmm7, %xmm8   # xmm8 = A[i][j][k-1] + A[i][j][k+1]
	addsd %xmm3, %xmm5   # xmm5 = first two pairs
	addsd %xmm8, %xmm5   # xmm5 = sum of all 6 neighbors

	# Multiply by 0.125
	mulsd %xmm6, %xmm5   # xmm5 = 0.125 * sum of neighbors

	# 0.25 * center
	movsd $.25, %xmm9
	mulsd %xmm1, %xmm9   # xmm9 = 0.25 * A[i][j][k]

	# Add
	addsd %xmm9, %xmm5   # xmm5 = result

	# Store to B[i][j][k]
	movsd %xmm5, (%r15,%rax)

	# Increment k
	addq $1, %rbx
	jmp .Lk_loop_1

.Lj_loop_1_inc:
	addq $1, %r11
	jmp .Lj_loop_1

.Li_loop_1_inc:
	addq $1, %r10
	jmp .Li_loop_1

.Lj_loop_2:
	# Second pass: compute A from B
	# for i = 1 to n-2
	movq $1, %r10  # i
.Li_loop_2:
	cmpq %r9, %r10
	jge .Louter_loop_done

	# for j = 1 to n-2
	movq $1, %r11  # j
.Lj_loop_2:
	cmpq %r9, %r11
	jge .Li_loop_2_inc

	# for k = 1 to n-2
	movq $1, %rbx  # k
.Lk_loop_2:
	cmpq %r9, %rbx
	jge .Lj_loop_2_inc

	# Compute AT(A, i, j, k) from B
	# Same index calculation
	movq %r10, %rax
	imulq %r8, %rax
	addq %r11, %rax
	imulq %r8, %rax
	addq %rbx, %rax

	# Load center: B[i][j][k]
	movsd 0(%r15,%rax), %xmm1

	# Load neighbors from B
	movq %r8, %rcx
	imulq %r8, %rcx       # n*n
	movsd (%r15,%rax,%rcx), %xmm2  # B[i+1][j][k]
	movsd -(%r15,%rax,%rcx), %xmm3  # B[i-1][j][k]
	movsd (%r15,%rax,%r8), %xmm4   # B[i][j+1][k]
	movsd -(%r15,%rax,%r8), %xmm5  # B[i][j-1][k]
	movsd 8(%r15,%rax), %xmm7      # B[i][j][k+1]
	movsd -8(%r15,%rax), %xmm8     # B[i][j][k-1]

	# Sum of neighbors
	addsd %xmm2, %xmm3
	addsd %xmm4, %xmm5
	addsd %xmm7, %xmm8
	addsd %xmm3, %xmm5
	addsd %xmm8, %xmm5

	# Multiply by 0.125
	mulsd %xmm6, %xmm5

	# 0.25 * center
	mulsd %xmm1, %xmm9   # xmm9 was 0.25, now 0.25*center

	# Add
	addsd %xmm9, %xmm5

	# Store to A[i][j][k]
	movsd %xmm5, (%r14,%rax)

	# Increment k
	addq $1, %rbx
	jmp .Lk_loop_2

.Lj_loop_2_inc:
	addq $1, %r11
	jmp .Lj_loop_2

.Li_loop_2_inc:
	addq $1, %r10
	jmp .Li_loop_2

.Louter_loop_done:
	# Decrement tsteps
	decq %r12
	jmp .Louter_loop

.Ldone:
	# Restore registers
	popq %r10
	popq %r9
	popq %r8
	popq %r15
	popq %r14
	popq %r13
	popq %r12
	popq %rbx
	popq %rbp
	ret

	.size heat3d, .-heat3d
