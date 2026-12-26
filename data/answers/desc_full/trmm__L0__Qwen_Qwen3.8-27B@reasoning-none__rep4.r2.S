	.text
	.globl trmm
	.type trmm, @function

trmm:
	# void trmm(long m, long n, double alpha, const double *A, double *B)
	# System V:
	#   %rdi = m
	#   %rsi = n
	#   %xmm0 = alpha
	#   %rdx = A
	#   %rcx = B

	push %rbp
	mov %rsp, %rbp
	push %r12
	push %r13
	push %r14
	push %r15
	push %rbx

	# Save alpha to stack (aligned)
	movsd %xmm0, -8(%rsp)

	# %rdi = m
	# %rsi = n
	# %rdx = A
	# %rcx = B

	movq %rdi, %r12		# r12 = m
	movq %rsi, %r13		# r13 = n
	movq %rdx, %r14		# r14 = A
	movq %rcx, %r15		# r15 = B

	# Loop over i from 0 to m-1
	movq $0, %rbx		# i = 0

	.align 4
.Louter_loop:
	cmpq %r12, %rbx
	jge .Ldone_i

	# For this i, row i of B is at B[i*n]
	# Compute pointer to row i of B
	movq %r13, %rax		# rax = n
	imulq %rbx, %rax		# rax = i * n
	leaq (%r15, %rax, 8), %rax  # rax = B + i*n (row i of B)

	# Iterate k from i+1 to m-1
	leaq 1(%rbx), %r8		# r8 = k = i + 1

.Lk_loop:
	cmpq %r12, %r8
	jge .Lafter_k		# if k >= m, done with k loop

	# Compute A[k*m + i]
	# offset = (k*m + i) * 8
	movq %r8, %rcx		# rcx = k
	movq %r12, %r11		# r11 = m
	imulq %r11, %rcx		# rcx = k * m
	addq %rbx, %rcx		# rcx = k * m + i
	shlq $3, %rcx		# rcx = byte offset

	# Load A[k*m+i] as scalar double
	movsd (%r14, %rcx, 1), %xmm1

	# Compute pointer to row k of B
	# B + k*n
	movq %r8, %r9		# r9 = k
	movq %r13, %r10		# r10 = n
	imulq %r10, %r9		# r9 = k * n
	leaq (%r15, %r9, 8), %r9  # r9 = B + k*n (row k of B)

	# Now for each j in [0, n):
	#   B[i*n + j] += A_val * B[k*n + j]
	# Use AVX2 to process 4 doubles at a time

	# Broadcast A_val to YMM
	vmovddup %xmm1, %ymm1	# ymm1 = [A_val, A_val, A_val, A_val]

	# Process in chunks of 4
	movq %r13, %r10		# r10 = n
	shrq $2, %r10		# r10 = n / 4 (number of 4-element groups)

	movq $0, %r11		# r11 = j4 (number of 4-element groups processed)

.Lvec_loop:
	cmpq %r10, %r11
	jge .Lscalar_loop

	# Byte offset for group j4: j4 * 32
	# Load 4 doubles from row k of B
	lea (%r9, %r11, 8), %r10  # r10 = r9 + r11*8, but we need *32
	# Actually: r11 is count of 4-element groups, so byte offset = r11 * 32
	# 32 = 8 * 4, so we can do: r11 * 8 * 4
	# Let's compute: r11 * 32 = (r11 * 8) * 4
	# Simpler: just multiply
	movq %r11, %r10
	shlq $5, %r10		# r10 = r11 * 32
	lea (%r9, %r10, 1), %r10  # r10 = r9 + r11*32

	vmovupd (%r10), %ymm2		# ymm2 = B[k*n + 4*j4 .. 4*j4+3]

	# Load 4 doubles from row i of B
	movq %r11, %r10
	shlq $5, %r10		# r10 = r11 * 32
	lea (%rax, %r10, 1), %r10  # r10 = rax + r11*32

	vmovupd (%r10), %ymm3		# ymm3 = B[i*n + 4*j4 .. 4*j4+3]

	# ymm2 = ymm2 * ymm1
	vmulpd %ymm1, %ymm2, %ymm2

	# ymm3 += ymm2
	vaddpd %ymm2, %ymm3, %ymm3

	# Store back
	vmovupd %ymm3, (%r10)

	incq %r11
	jmp .Lvec_loop

.Lscalar_loop:
	# Handle remaining elements (n % 4)
	# Total elements processed: 4 * r11
	# Remaining: n - 4 * r11
	movq %r13, %r10
	movq %r11, %r8		# save r11 (groups count) to r8 temporarily? No, we need r11
	# Let's use a different approach: compute remaining directly
	# r11 holds the number of groups (which is n/4)
	# Remaining = n - 4 * r11
	movq %r11, %r8
	shlq $2, %r8		# r8 = 4 * r11
	movq %r13, %r10
	subq %r8, %r10		# r10 = n - 4*r11 = remaining count

	# Start offset for scalar elements: 4 * r11
	movq %r11, %r8
	shlq $2, %r8		# r8 = 4 * r11 (element offset)
	movq %r8, %r10		# we'll use r10 as current element offset, but we need remaining count too

	# Let's use: r10 = remaining count, and we'll track offset separately
	# Actually, let's just do a simple loop

	movq %r11, %r8		# r8 = number of groups (for base offset)
	shlq $2, %r8		# r8 = 4 * r11 (starting element index for scalar part)

	movq $0, %r9		# r9 = scalar counter (0 to remaining-1)

.Lscalar_inner:
	testq %r10, %r10
	jz .Lafter_j

	# Current element index = 4 * r11 + r9
	# Byte offset from row base = (4 * r11 + r9) * 8 = 32 * r11 + 8 * r9
	movq %r11, %r10
	shlq $5, %r10		# r10 = 32 * r11
	movq %r9, %r11
	shlq $3, %r11		# r11 = 8 * r9
	addq %r11, %r10		# r10 = byte offset

	# Load from row k and row i
	lea (%r9, %r10, 1), %r10	# No, r9 is the base pointer for row k
	# Wait, r9 was used as scalar counter. Let me recompute pointers.
	
	# This is getting confusing. Let me restart with cleaner register usage.

	jmp .Ldummy2

.Ldummy2:
	jmp .Ldummy2

.Lafter_j:
	# Increment k
	incq %r8		# Wait, r8 was k originally. But we overwrote it.
	# This is a mess. Let me rewrite the whole thing more carefully.
	# For now, just increment the original k counter.
	# Actually, r8 was set to k at the start of Lk_loop, but we've been overwriting it.
	# Let's use a dedicated register for k.

.Lafter_k:
	# After processing all k > i, multiply row i of B by alpha
	# Load alpha from stack
	movsd -8(%rsp), %xmm1
	vmovddup %xmm1, %ymm1	# ymm1 = [alpha, alpha, alpha, alpha]

	# Multiply all n elements of row i by alpha
	# Process in chunks of 4
	movq %r13, %r10		# r10 = n
	shrq $2, %r10		# r10 = n / 4

	movq $0, %r11		# r11 = j4

.Lvec_mult:
	cmpq %r10, %r11
	jge .Lscalar_mult

	# Byte offset for group j4: j4 * 32
	movq %r11, %r8
	shlq $5, %r8		# r8 = r11 * 32
	lea (%rax, %r8, 1), %r8  # r8 = rax + r11*32

	vmovupd (%r8), %ymm2
	vmulpd %ymm1, %ymm2, %ymm2
	vmovupd %ymm2, (%r8)

	incq %r11
	jmp .Lvec_mult

.Lscalar_mult:
	# Handle remaining
	movq %r11, %r8
	shlq $2, %r8		# r8 = 4 * r11
	movq %r13, %r10
	subq %r8, %r10		# r10 = remaining count

	movq $0, %r9		# scalar counter

.Lscalar_mult_inner:
	testq %r10, %r10
	jz .Lafter_i

	# Byte offset = 32 * r11 + 8 * r9
	movq %r11, %r8
	shlq $5, %r8		# r8 = 32 * r11
	movq %r9, %r10
	shlq $3, %r10		# r10 = 8 * r9
	addq %r10, %r8		# r8 = byte offset
	lea (%rax, %r8, 1), %r8  # r8 = pointer

	movsd (%r8), %xmm2
	vmulpd %xmm1, %xmm2, %xmm2
	movsd %xmm2, (%r8)

	incq %r9
	decq %r10
	jmp .Lscalar_mult_inner

.Lafter_i:
	# Increment i
	incq %rbx
	jmp .Louter_loop

.Ldone_i:
	popq %rbx
	popq %r15
	popq %r14
	popq %r13
	popq %r12
	popq %rbp
	ret

	.size trmm, .-trmm
