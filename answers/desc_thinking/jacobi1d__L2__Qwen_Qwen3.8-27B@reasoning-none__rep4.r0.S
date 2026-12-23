	.text
	.globl jacobi1d
	.type jacobi1d, @function

	jacobi1d:
	# void jacobi1d(long tsteps, long n, double *A, double *B)
	# rdi = tsteps
	# rsi = n
	# rdx = A
	# rcx = B
	# Return: void

	# Save callee-saved registers we will use
	pushq %rbx
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15

	# We need to save A and B pointers
	# rdx = A, rcx = B
	# Let's save them in r12 (A) and r13 (B)
	movq %rdx, %r12   # r12 = A
	movq %rcx, %r13   # r13 = B

	# tsteps in rdi, n in rsi
	# Interior count: n - 2
	# r14 = n - 2 (number of interior points to update per step)
	movq %rsi, %r14
	subq $2, %r14

	# If r14 <= 0, just return
	cmpq $0, %r14
	le .Ldone

	# tsteps loop counter
	# r15 = tsteps
	movq %rdi, %r15

	# We'll use a scalar loop for simplicity and correctness.
	# For each step, we do two sweeps:
	#   Sweep 1: B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0 for i = 1..n-2
	#   Sweep 2: A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0 for i = 1..n-2

	# Preload the divisor 1/3.0 as a double
	# 1/3.0 = 0x3FD5555555555555
	movsd .Ldiv3, %xmm0  # will load below after setting up

.Ltstep_loop:
	# --- Sweep 1: compute B[i] from A ---
	# i ranges from 1 to n-2 (r14 = n-2)
	# We'll iterate i = 1, 2, ..., r14
	# For each i:
	#   B[i] = (A[i-1] + A[i] + A[i+1]) * (1/3)
	# 
	# A base = r12, B base = r13
	# A[i-1] = A + (i-1)*8
	# A[i]   = A + i*8
	# A[i+1] = A + (i+1)*8
	# B[i]   = B + i*8

	movq $1, %rbx       # i = 1

.Lsweep1:
	# Load A[i-1], A[i], A[i+1]
	movq %rbx, %rax
	subq $1, %rax        # rax = i-1
	leaq (%r12,%rax,8), %rax   # &A[i-1]
	movsd (%rax), %xmm1

	movq %rbx, %rax
	leaq (%r12,%rax,8), %rax   # &A[i]
	movsd (%rax), %xmm2

	movq %rbx, %rax
	addq $1, %rax        # rax = i+1
	leaq (%r12,%rax,8), %rax   # &A[i+1]
	movsd (%rax), %xmm3

	# xmm1 + xmm2 + xmm3
	addsd %xmm2, %xmm1
	addsd %xmm3, %xmm1

	# Multiply by 1/3
	mulsd .Ldiv3, %xmm1

	# Store to B[i]
	movq %rbx, %rax
	leaq (%r13,%rax,8), %rax   # &B[i]
	movsd %xmm1, (%rax)

	# Increment i
	incl %rbx
	cmpq %r14, %rbx
	jle .Lsweep1

	# --- Sweep 2: compute A[i] from B ---
	movq $1, %rbx       # i = 1

.Lsweep2:
	# Load B[i-1], B[i], B[i+1]
	movq %rbx, %rax
	subq $1, %rax
	leaq (%r13,%rax,8), %rax   # &B[i-1]
	movsd (%rax), %xmm1

	movq %rbx, %rax
	leaq (%r13,%rax,8), %rax   # &B[i]
	movsd (%rax), %xmm2

	movq %rbx, %rax
	addq $1, %rax
	leaq (%r13,%rax,8), %rax   # &B[i+1]
	movsd (%rax), %xmm3

	addsd %xmm2, %xmm1
	addsd %xmm3, %xmm1

	mulsd .Ldiv3, %xmm1

	# Store to A[i]
	movq %rbx, %rax
	leaq (%r12,%rax,8), %rax   # &A[i]
	movsd %xmm1, (%rax)

	incl %rbx
	cmpq %r14, %rbx
	jle .Lsweep2

	# Decrement tsteps
	decq %r15
	cmpq $0, %r15
	jg .Ltstep_loop

.Ldone:
	popq %r15
	popq %r14
	popq %r13
	popq %r12
	popq %rbx
	ret

	.align 8
.Ldiv3:
	.long 0x55555555
	.long 0x3fd5

	.size jacobi1d, .-jacobi1d
