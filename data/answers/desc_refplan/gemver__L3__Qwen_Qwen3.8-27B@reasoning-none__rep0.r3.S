	.text
	.globl gemver
	.type gemver, @function
	.code32
	.code64

gemver:
	pushq %rbx
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15

	# Load stack arguments (System V: 6th through 9th args)
	movq 40(%rsp), %r10      # w
	movq 48(%rsp), %r11      # x
	movq 56(%rsp), %rbx      # y
	movq 64(%rsp), %r12      # z

	movq %rdi, %r14          # r14 = n
	movq %rdi, %r15          # r15 = n & ~3 (vector length)
	andq $~3, %r15

	# Save alpha and beta
	vmovsd %xmm0, -8(%rsp)   # alpha
	vmovsd %xmm1, -16(%rsp)  # beta

	# ---- Step 1: Update A with outer products ----
	# A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
	movq %r14, %r13          # r13 = loop counter (rows)
1:
	testq %r13, %r13
	jle 3f

	# Load u1[i] and u2[i]
	movsd (%rdx,%r13,8), %xmm0    # u1[i]
	vbroadcastsd %xmm0, %ymm0
	movsd (%r8,%r13,8), %xmm1     # u2[i]
	vbroadcastsd %xmm1, %ymm1

	# Compute row pointer: A + i * n * 8
	movq %r13, %rax
	imulq %r14, %rax
	shlq $3, %rax
	addq %rsi, %rax               # rax = &A[i][0]

	# Vector part: process 4 doubles at a time
	movq %r15, %rcx               # rcx = number of 4-double vectors
	movq %rax, %rdi               # rdi = A row pointer
	movq %rcx, %rsi               # rsi = v1 pointer (starts at v1 base)
	movq %rcx, %r15               # r15 = v2 pointer (starts at v2 base)
	
	# Fix: need to load v1 and v2 pointers properly
	movq %rcx, %rsi
	movq %rcx, %r15
	
	# Actually, I need to use the original v1 and v2 pointers
	# Let me use different registers for the inner loop pointers
	# rdi = A row, rsi = v1 ptr, r15 = v2 ptr
	
	# Save v1 and v2 bases
	# v1 is in rcx originally, v2 is in r9
	# Let me reload them
	
	# For the inner loop, I'll use:
	# rdi = A row ptr
	# rsi = v1 ptr  
	# r15 = v2 ptr
	
	# Initialize them
	movq %rcx, %rsi    # v1 base
	movq %r9, %r15     # v2 base

2:
	testq %rcx, %rcx
	jle 4f

	# Vector iteration: process 4 doubles
	vmovupd (%rdi), %ymm2
	vmovupd 16(%rdi), %ymm3
	vmovupd (%rsi), %ymm4
	vmovupd 16(%rsi), %ymm5
	vmovupd (%r15), %ymm6
	vmovupd 16(%r15), %ymm7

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
	addq $32, %r15
	decq %rcx
	jmp 2b
4:
	# Scalar tail
	movq %r14, %rax
	subq %r15, %rax               # rax = n - (n&~3) = number of scalar elements
	testq %rax, %rax
	jle 5f

	# For scalar tail, col goes from r15 to n-1
	# rdi, rsi, r15 point to the start of the scalar part
	movq %r15, %rcx               # rcx = column index (in doubles)
6:
	vmovsd (%rsi,%rcx,8), %xmm4
	vmovsd (%r15,%rcx,8), %xmm6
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
	addq $8, %rdx                 # u1 += 1
	addq $8, %r8                  # u2 += 1
	decq %r13
	jmp 1b
3:
	# ---- Step 2: x += beta * A^T * y ----
	# For each row r: x[c] += beta * y[r] * A[r][c]
	movq %r14, %r13               # r13 = row counter
7:
	testq %r13, %r13
	jle 9f

	# Row r = r13
	movsd (%rbx,%r13,8), %xmm0    # y[r]
	vmulsd -16(%rsp), %xmm0, %xmm0   # beta * y[r]
	vbroadcastsd %xmm0, %ymm0

	# Compute row pointer
	movq %r13, %rax
	imulq %r14, %rax
	shlq $3, %rax
	addq %rsi, %rax               # rax = &A[r][0]

	# Vector part
	movq %r15, %rcx               # n&~3
	movq %rax, %rdi               # A row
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
	decq %r13
	jmp 7b
9:
	# ---- Step 3: x += z ----
	movq %r15, %rcx               # n&~3
	movq %r11, %rdi               # x
	movq %r12, %rsi               # z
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
	# ---- Step 4: w += alpha * A * x ----
	# For each row i: d = dot(A[i], x), w[i] += alpha * d
	movq %r14, %r13               # row counter
18:
	testq %r13, %r13
	jle 20f

	# Row i = r13
	# Compute dot product of A[i] with x
	movq %r13, %rax
	imulq %r14, %rax
	shlq $3, %rax
	addq %rsi, %rax               # rax = &A[i][0]

	vpxor %ymm0, %ymm0, %ymm0     # accumulator

	movq %r15, %rcx               # n&~3
	movq %rax, %rdi               # A row
	movq %r11, %rsi               # x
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
	# Sum them
	vmovhps %xmm0, %xmm1           # xmm1 = [d2, d3]
	vaddpd %xmm1, %xmm0, %xmm0    # xmm0 = [d0+d2, d1+d3]
	vmovhps %xmm0, %xmm1           # xmm1 = [d1+d3]
	vaddsd %xmm1, %xmm0, %xmm0    # xmm0 = [d0+d1+d2+d3]

	# w[i] += alpha * d
	vmulsd -8(%rsp), %xmm0, %xmm0   # alpha * d
	vmovsd (%r10,%r13,8), %xmm1   # w[i]
	vaddsd %xmm0, %xmm1, %xmm1
	vmovsd %xmm1, (%r10,%r13,8)

	decq %r13
	jmp 18b
20:
	vzeroupper
	popq %r15
	popq %r14
	popq %r13
	popq %r12
	popq %rbx
	ret

	.size gemver, .-gemver
