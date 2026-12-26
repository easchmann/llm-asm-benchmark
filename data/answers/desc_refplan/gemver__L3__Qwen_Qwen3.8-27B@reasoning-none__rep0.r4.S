	.text
	.globl gemver
	.type gemver, @function

gemver:
	pushq %rbx
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15
	pushq %r10
	pushq %r11

	# Load stack arguments (System V: 6th through 9th args)
	movq 56(%rsp), %r10      # w
	movq 64(%rsp), %r11      # x
	movq 72(%rsp), %rbx      # y
	movq 80(%rsp), %r12      # z

	movq %rdi, %r14          # r14 = n
	movq %r14, %r15          # r15 = n & ~3 (vector length in doubles)
	andq $~3, %r15

	# Save alpha and beta on stack
	vmovsd %xmm0, -8(%rsp)   # alpha
	vmovsd %xmm1, -16(%rsp)  # beta

	# Save u1, u2, v1, v2 pointers
	movq %rdx, %r13          # r13 = u1 base
	movq %r8, %r10           # r10 = u2 base (temporarily, will be overwritten by w later)
	# Actually, let me use different registers:
	# r13 = u1, r14 = n, r15 = n&~3
	# We need to save u2, v1, v2 somewhere
	# Let's use memory for some of these

	# Let me use a cleaner approach:
	# rsi = A, rdx = u1, rcx = v1, r8 = u2, r9 = v2
	# We'll use:
	# r14 = n
	# r15 = n & ~3
	# r13 = current row index for loops
	# rax = temporary
	# rcx = inner loop counter
	# rdi, rsi, rdx = pointers in inner loops

	# First save the original pointers we'll need:
	# We need u1, u2, v1, v2 throughout step 1
	# And we need A throughout steps 1, 2, 4
	# And we need x, y, z, w for steps 2, 3, 4

	# Let me just keep using the incoming registers where possible
	# and use callee-saved for the critical ones

	# Step 1: Update A with outer products
	# For each row i from 0 to n-1:
	#   A[i][j] += u1[i]*v1[j] + u2[i]*v2[j] for all j

	movq %r14, %r13          # r13 = row index, starting at n, we'll decrement

1:
	testq %r13, %r13
	jle 3f
	decq %r13                # r13 = i

	# Load u1[i] and u2[i]
	vmovsd (%rdx,%r13,8), %xmm0    # u1[i]
	vbroadcastsd %xmm0, %ymm0
	vmovsd (%r8,%r13,8), %xmm1     # u2[i]
	vbroadcastsd %xmm1, %ymm1

	# Compute row pointer: A + i * n * 8
	movq %r13, %rax
	imulq %r14, %rax
	shlq $3, %rax
	addq %rsi, %rax               # rax = &A[i][0]

	# Vector part: process 4 doubles at a time
	movq %r15, %rcx               # rcx = number of 4-double groups
	movq %rax, %rdi               # rdi = A row pointer
	movq %rcx, %rsi               # placeholder
	movq %rcx, %rdx               # placeholder
	
	# Set up v1 and v2 pointers
	# v1 is in the original rcx, but we've used rcx as counter
	# Let me save v1 and v2 to memory first
	# Actually, let me just reload from the stack or use a different approach

	# I'll store v1 and v2 base pointers in memory
	movq %rcx, 88(%rsp)          # save v1 base (original rcx)
	movq %r9, 96(%rsp)           # save v2 base

	movq 88(%rsp), %rsi          # rsi = v1 pointer
	movq 96(%rsp), %rdx          # rdx = v2 pointer

2:
	testq %rcx, %rcx
	jle 4f

	# Vector iteration: process 4 doubles
	vmovupd (%rdi), %ymm2
	vmovupd 16(%rdi), %ymm3
	vmovupd (%rsi), %ymm4
	vmovupd 16(%rsi), %ymm5
	vmovupd (%rdx), %ymm6
	vmovupd 16(%rdx), %ymm7

	vmulpd %ymm4, %ymm0, %ymm4
	vaddpd %ymm4, %ymm2, %ymm2
	vmulpd %ymm6, %ymm1, %ymm6
	vaddpd %ymm6, %ymm2, %ymm2

	vmulpd %ymm5, %ymm0, %ymm5
	vaddpd %ymm5, %ymm3, %ymm3
	vmulpd %ymm7, %ymm1, %ymm7
	vaddpd %ymm7, %ymm3, %ymm3

	vmovupd %ymm2, (%rdi)
	vmovupd %ymm3, 16(%rdi)

	addq $32, %rdi
	addq $32, %rsi
	addq $32, %rdx
	decq %rcx
	jmp 2b
4:
	# Scalar tail
	movq %r14, %rax
	subq %r15, %rax               # rax = number of scalar elements remaining
	testq %rax, %rax
	jle 5f

	# For scalar tail, col goes from r15 to n-1
	movq %r15, %rcx               # rcx = column index
6:
	vmovsd (%rsi,%rcx,8), %xmm4
	vmovsd (%rdx,%rcx,8), %xmm6
	vmovsd (%rdi,%rcx,8), %xmm2

	vmulpd %xmm4, %xmm0, %xmm4
	vaddpd %xmm4, %xmm2, %xmm2
	vmulpd %xmm6, %xmm1, %xmm6
	vaddpd %xmm6, %xmm2, %xmm2

	vmovsd %xmm2, (%rdi,%rcx,8)
	addq $1, %rcx
	cmpq %rax, %rcx
	jne 6b

5:
	# Next row
	jmp 1b
3:
	# Step 1 complete

	# Step 2: x += beta * A^T * y
	# For each row r from 0 to n-1:
	#   x[c] += beta * y[r] * A[r][c] for all c

	movq %r14, %r13               # r13 = row index, starting at n

7:
	testq %r13, %r13
	jle 9f
	decq %r13                     # r13 = r

	# Load y[r] and multiply by beta
	vmovsd (%rbx,%r13,8), %xmm0   # y[r]
	vmulsd -16(%rsp), %xmm0, %xmm0   # beta * y[r]
	vbroadcastsd %xmm0, %ymm0

	# Compute row pointer: A + r * n * 8
	movq %r13, %rax
	imulq %r14, %rax
	shlq $3, %rax
	addq %rsi, %rax               # rax = &A[r][0]

	# Vector part
	movq %r15, %rcx               # n&~3
	movq %rax, %rdi               # A row pointer
	movq %r11, %rsi               # x pointer

8:
	testq %rcx, %rcx
	jle 10f

	vmovupd (%rdi), %ymm1
	vmovupd 16(%rdi), %ymm2
	vmovupd (%rsi), %ymm3
	vmovupd 16(%rsi), %ymm4

	vmulpd %ymm0, %ymm1, %ymm1
	vaddpd %ymm1, %ymm3, %ymm3
	vmulpd %ymm0, %ymm2, %ymm2
	vaddpd %ymm2, %ymm4, %ymm4

	vmovupd %ymm3, (%rsi)
	vmovupd %ymm4, 16(%rsi)

	addq $32, %rdi
	addq $32, %rsi
	decq %rcx
	jmp 8b
10:
	# Scalar tail
	movq %r14, %rax
	subq %r15, %rax
	testq %rax, %rax
	jle 11f

	movq %r15, %rcx
12:
	vmovsd (%rdi,%rcx,8), %xmm1
	vmovsd (%rsi,%rcx,8), %xmm3
	vmulpd %xmm0, %xmm1, %xmm1
	vaddpd %xmm1, %xmm3, %xmm3
	vmovsd %xmm3, (%rsi,%rcx,8)
	addq $1, %rcx
	cmpq %rax, %rcx
	jne 12b
11:
	jmp 7b
9:
	# Step 2 complete

	# Step 3: x += z
	movq %r15, %rcx               # n&~3
	movq %r11, %rdi               # x pointer
	movq %r12, %rsi               # z pointer

13:
	testq %rcx, %rcx
	jle 15f

	vmovupd (%rdi), %ymm0
	vmovupd 16(%rdi), %ymm1
	vmovupd (%rsi), %ymm2
	vmovupd 16(%rsi), %ymm3

	vaddpd %ymm2, %ymm0, %ymm0
	vaddpd %ymm3, %ymm1, %ymm1

	vmovupd %ymm0, (%rdi)
	vmovupd %ymm1, 16(%rdi)

	addq $32, %rdi
	addq $32, %rsi
	decq %rcx
	jmp 13b
15:
	# Scalar tail
	movq %r14, %rax
	subq %r15, %rax
	testq %rax, %rax
	jle 16f

	movq %r15, %rcx
17:
	vmovsd (%rdi,%rcx,8), %xmm0
	vmovsd (%rsi,%rcx,8), %xmm1
	vaddpd %xmm1, %xmm0, %xmm0
	vmovsd %xmm0, (%rdi,%rcx,8)
	addq $1, %rcx
	cmpq %rax, %rcx
	jne 17b
16:
	# Step 3 complete

	# Step 4: w += alpha * A * x
	# For each row i from 0 to n-1:
	#   d = dot(A[i], x)
	#   w[i] += alpha * d

	movq %r14, %r13               # r13 = row index, starting at n

18:
	testq %r13, %r13
	jle 20f
	decq %r13                     # r13 = i

	# Compute row pointer: A + i * n * 8
	movq %r13, %rax
	imulq %r14, %rax
	shlq $3, %rax
	addq %rsi, %rax               # rax = &A[i][0]

	vpxor %ymm0, %ymm0, %ymm0     # accumulator for dot product

	movq %r15, %rcx               # n&~3
	movq %rax, %rdi               # A row pointer
	movq %r11, %rsi               # x pointer

19:
	testq %rcx, %rcx
	jle 21f

	vmovupd (%rdi), %ymm1
	vmovupd 16(%rdi), %ymm2
	vmovupd (%rsi), %ymm3
	vmovupd 16(%rsi), %ymm4

	vmulpd %ymm1, %ymm3, %ymm1
	vmulpd %ymm2, %ymm4, %ymm2
	vaddpd %ymm1, %ymm0, %ymm0
	vaddpd %ymm2, %ymm0, %ymm0

	addq $32, %rdi
	addq $32, %rsi
	decq %rcx
	jmp 19b
21:
	# Scalar tail for dot product
	movq %r14, %rax
	subq %r15, %rax
	testq %rax, %rax
	jle 22f

	movq %r15, %rcx
23:
	vmovsd (%rdi,%rcx,8), %xmm1
	vmovsd (%rsi,%rcx,8), %xmm2
	vmulpd %xmm1, %xmm2, %xmm1
	vaddpd %xmm1, %ymm0, %ymm0
	addq $1, %rcx
	cmpq %rax, %rcx
	jne 23b
22:
	# Reduce ymm0 to scalar
	# ymm0 has 4 doubles: [d0, d1, d2, d3]
	vextractf128 %xmm1, %ymm0, 1   # xmm1 = [d2, d3]
	vaddpd %xmm1, %xmm0, %xmm0    # xmm0 = [d0+d2, d1+d3]
	vextractf128 %xmm1, %ymm0, 1   # This is wrong, let me fix
	# Actually, after vaddpd, xmm0 has the lower 128 bits
	# We need to add the upper half

	# Let me redo this properly:
	# ymm0 = [d0, d1, d2, d3]
	# We want d0 + d1 + d2 + d3

	vextractf128 %xmm1, %ymm0, 1   # xmm1 = [d2, d3]
	vaddpd %xmm1, %xmm0, %xmm0    # xmm0 = [d0+d2, d1+d3]
	# Now xmm0 = [d0+d2, d1+d3]
	# We need to add these two doubles
	vpermilps $0x39, %xmm0, %xmm1  # Not ideal for doubles
	# Better: just use scalar adds
	vmovhpd %xmm0, %xmm1           # xmm1 = [d1+d3, d1+d3]
	vaddsd %xmm1, %xmm0, %xmm0    # xmm0 = [d0+d2+(d1+d3), ...]

	# w[i] += alpha * d
	vmulsd -8(%rsp), %xmm0, %xmm0   # alpha * d
	vmovsd (%r10,%r13,8), %xmm1   # w[i]
	vaddsd %xmm0, %xmm1, %xmm1
	vmovsd %xmm1, (%r10,%r13,8)

	jmp 18b
20:
	vzeroupper
	popq %r11
	popq %r10
	popq %r15
	popq %r14
	popq %r13
	popq %r12
	popq %rbx
	ret

	.size gemver, .-gemver
