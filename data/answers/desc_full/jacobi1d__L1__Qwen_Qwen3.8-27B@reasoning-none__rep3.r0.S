	.text
	.globl jacobi1d
	.type	jacobi1d, @function

jacobi1d:
	# void jacobi1d(long tsteps, long n, double *A, double *B)
	# %rdi = tsteps
	# %rsi = n
	# %rdx = A
	# %rcx = B
	#
	# We repeat tsteps times:
	#   for i in 1..n-2: B[i] = (A[i-1]+A[i]+A[i+1])/3
	#   for i in 1..n-2: A[i] = (B[i-1]+B[i]+B[i+1])/3
	#
	# Strategy: use a constant 1/3.0 and multiply, or use division.
	# Let's use vdivpd or compute (a+b+c)/3.
	# We'll precompute 1.0/3.0 as a double constant.

	# Check if tsteps == 0 (shouldn't happen per spec, but be safe)
	cmpq	$0, %rdi
	jle	.Ldone

	# Save callee-saved registers if needed. We'll use %rbx, %r12, %r13, %r14, %r15
	# Actually, let's think about what we need.

	# We need:
	# - pointers A, B
	# - n
	# - tsteps counter
	# - loop variables

	# Let's save some registers. We'll use:
	# %rdi = tsteps (counter)
	# %rsi = n
	# %rdx = A
	# %rcx = B
	#
	# We need to preserve these across the inner loops. Let's move them to callee-saved regs.
	# Actually, we can just use them directly and be careful.

	# Let me restructure:
	# Outer loop: tsteps iterations
	#   Inner loop 1: compute B[1..n-2] from A
	#   Inner loop 2: compute A[1..n-2] from B

	# We'll use scalar SSE2/AVX for clarity and correctness.
	# Since n is runtime, we do a simple loop.

	# Let's use:
	# %rdi = tsteps (decrementing)
	# %rsi = n
	# %rdx = A
	# %rcx = B
	# %r12 = i (index in inner loops)
	# %r13 = n_minus_2 (n-2)
	# %r14 = ptr to A + i
	# %r15 = ptr to B + i

	# But we need to be careful with the 1/3 division. Let's use a constant.

	# Load 1/3 as a double
	# 1.0/3.0 = 0.333333333333333314829616256247390992939472198486328125
	# In hex: 0x3FC5555555555555

	# Let's use a simpler approach: compute sum and divide by 3.
	# Actually, let's just use vdivpd with a vector containing 3.0, or multiply by 1/3.

	# I'll use scalar operations for clarity.

	# Setup:
	movq	%rdi, %r11	# r11 = tsteps (using r11 as temp, it's caller-saved)
	movq	%rsi, %r12	# r12 = n
	movq	%rdx, %r13	# r13 = A
	movq	%rcx, %r14	# r14 = B

	# r15 = n - 2
	movq	%r12, %r15
	subq	$2, %r15	# r15 = n-2

	# We'll use a constant for 3.0
	# Let's create a constant pool entry

.Louter:
	# Check if tsteps remaining
	cmpq	$0, %r11
	jle	.Ldone

	# Inner loop 1: compute B[i] = (A[i-1] + A[i] + A[i+1]) / 3 for i = 1 to n-2
	# i starts at 1, ends at n-2
	# A pointer = r13, B pointer = r14

	movq	$1, %r8	# i = 1
	# We need a constant 3.0
	# Let me use a different approach: load the values and use vdivpd

.Linner1:
	cmpq	%r15, %r8
	jg	.Linner1_done

	# A[i-1], A[i], A[i+1]
	# A + i*8 - 8, A + i*8, A + i*8 + 8
	# Let's compute addresses
	movq	%r13, %rax
	movq	%r8, %rbx
	shlq	$3, %rbx	# rbx = i * 8
	addq	%rax, %rbx	# rbx = A + i*8
	# A[i] is at rbx
	# A[i-1] is at rbx - 8
	# A[i+1] is at rbx + 8

	movsd	-8(%rbx), %xmm0	# A[i-1]
	movsd	(%rbx), %xmm1	# A[i]
	movsd	8(%rbx), %xmm2	# A[i+1]

	addsd	%xmm1, %xmm0
	addsd	%xmm2, %xmm0

	# Divide by 3
	# We need 3.0 as a constant
	# Let's use a constant in .rodata or use a trick
	# I'll put a constant in .rodata

	movsd	.Ldiv3(%rip), %xmm3
	divsd	%xmm3, %xmm0

	# Store to B[i]
	movq	%r14, %rax
	movsd	%xmm0, (%rax,%rbx)

	incl	%r8
	jmp	.Linner1

.Linner1_done:
	# Inner loop 2: compute A[i] = (B[i-1] + B[i] + B[i+1]) / 3 for i = 1 to n-2
	movq	$1, %r8
.Linner2:
	cmpq	%r15, %r8
	jg	.Linner2_done

	# B[i-1], B[i], B[i+1]
	movq	%r14, %rax
	movq	%r8, %rbx
	shlq	$3, %rbx
	addq	%rax, %rbx	# rbx = B + i*8

	movsd	-8(%rbx), %xmm0	# B[i-1]
	movsd	(%rbx), %xmm1	# B[i]
	movsd	8(%rbx), %xmm2	# B[i+1]

	addsd	%xmm1, %xmm0
	addsd	%xmm2, %xmm0

	movsd	.Ldiv3(%rip), %xmm3
	divsd	%xmm3, %xmm0

	# Store to A[i]
	movq	%r13, %rax
	movsd	%xmm0, (%rax,%rbx)

	incl	%r8
	jmp	.Linner2

.Linner2_done:
	# Decrement tsteps
	decq	%r11
	jmp	.Louter

.Ldone:
	ret

	.section	.rodata
	.align	8
.Ldiv3:
	.long	0x55555555
	.long	0x3fc50000	# 3.0 in IEEE 754 double: 0x4008000000000000
	# Wait, 3.0 = 0x4008000000000000
	# Let me fix this

	.section	.rodata
	.align	8
.Ldiv3:
	.quad	0x4008000000000000	# 3.0

	.size	jacobi1d, .-jacobi1d
