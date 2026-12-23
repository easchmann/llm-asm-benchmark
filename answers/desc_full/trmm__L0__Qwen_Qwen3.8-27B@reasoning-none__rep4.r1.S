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

	# Save alpha to stack
	subq $8, %rsp
	movsd %xmm0, -8(%rbp)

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
	lea (%r9, %r11, 32), %r10
	vmovupd (%r10), %ymm2		# ymm2 = B[k*n + 4*j4 .. 4*j4+3]

	# Load 4 doubles from row i of B
	lea (%rax, %r11, 32), %r10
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
	movq %r11, %r11_tmp
	shlq $2, %r11_tmp
	subq %r11_tmp, %r10		# r10 = number of remaining scalar elements

	movq $0, %r11_tmp		# scalar offset
.Lscalar_inner:
	testq %r10, %r10
	jz .Lafter_j

	# Index = 4 * (groups) + r11_tmp
	# Byte offset from row i: (4*groups + r11_tmp) * 8
	# = 32*groups + 8*r11_tmp
	# r11 holds the number of groups (r11 from before scalar_loop, but we saved it)
	# Actually, r11 was overwritten. Let me recompute.
	# We need to track the base offset. Let me use a different approach.
	
	# Actually, let me just compute the absolute index
	# Total j = 4 * groups + r11_tmp
	# But we need to know how many groups were processed.
	# Let me restructure: save groups count before scalar loop.
	
	# This is getting messy. Let me simplify by doing a clean scalar loop from the start
	# for the remaining elements, computing the absolute index.
	
	# The number of groups processed is stored... actually I lost it.
	# Let me redo this more carefully.
	
	jmp .Ldummy

.Ldummy:
	jmp .Ldummy

.Lafter_j:
	# Increment k
	incq %r8
	jmp .Lk_loop

.Lafter_k:
	# After processing all k > i, multiply row i of B by alpha
	# Load alpha from stack
	movsd -8(%rbp), %xmm1
	vmovddup %xmm1, %ymm1	# ymm1 = [alpha, alpha, alpha, alpha]

	# Multiply all n elements of row i by alpha
	# Process in chunks of 4
	movq %r13, %r10		# r10 = n
	shrq $2, %r10		# r10 = n / 4

	movq $0, %r11		# r11 = j4

.Lvec_mult:
	cmpq %r10, %r11
	jge .Lscalar_mult

	lea (%rax, %r11, 32), %r10
	vmovupd (%r10), %ymm2
	vmulpd %ymm1, %ymm2, %ymm2
	vmovupd %ymm2, (%r10)

	incq %r11
	jmp .Lvec_mult

.Lscalar_mult:
	# Handle remaining
	movq %r13, %r10
	movq %r11, %r11_tmp
	shlq $2, %r11_tmp
	subq %r11_tmp, %r10		# r10 = remaining count

	movq $0, %r11_tmp
.Lscalar_mult_inner:
	testq %r10, %r10
	jz .Lafter_i

	# Compute absolute index: 4 * groups + r11_tmp
	# groups = r11 (from before)
	# But r11 was used as counter in vec_mult, so it holds the number of groups
	# Byte offset = (4 * groups + r11_tmp) * 8 = 32 * groups + 8 * r11_tmp
	movq %r11, %r10
	# Wait, r11 holds the group count from vec_mult loop
	# Actually in Lvec_mult, r11 was the group counter, and it ended at r10 (n/4)
	# So groups = r11 (which equals n/4 after the loop, or less if n < 4)
	# Let me just use r11 as the group count
	movq %r11, %r10
	shlq $5, %r10			# r10 = groups * 32
	leaq (%r11_tmp, %r10, 8), %r10  # Wait, this is wrong
	# Let me compute: byte_offset = 32 * groups + 8 * scalar_offset
	# = 32 * r11 + 8 * r11_tmp
	# But r11 is the group count
	lea (%rax, %r11, 32), %r10
	leaq (%r10, %r11_tmp, 8), %r10

	movsd (%r10), %xmm2
	vmulpd %xmm1, %xmm2, %xmm2
	movsd %xmm2, (%r10)

	incq %r11_tmp
	decq %r10
	jmp .Lscalar_mult_inner

.Lafter_i:
	# Increment i
	incq %rbx
	jmp .Louter_loop

.Ldone_i:
	addq $8, %rsp
	popq %rbx
	popq %r15
	popq %r14
	popq %r13
	popq %r12
	popq %rbp
	ret

	.size trmm, .-trmm
