	.file	"jacobi1d.S"
	.text
	.globl	jacobi1d
	.type	jacobi1d, @function

	jacobi1d:
	# System V ABI:
	# rdi = tsteps
	# rsi = n
	# rdx = A
	# rcx = B

	# We will use caller-saved registers to avoid stack frame overhead if possible,
	# but we need to preserve the original arguments across the loops.
	# Let's save the arguments into callee-saved registers to be safe and clean,
	# or just use r8-r11 and r12.
	# r8: tsteps
	# r9: n
	# r10: A ptr
	# r11: B ptr
	# r12: loop counter (inner)
	# r13: scratch / constant 1/3.0 pointer? No, let's keep 1/3.0 in ymm0/xmm0.

	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	pushq	%rbx

	movq	%rdi, %r8      # tsteps
	movq	%rsi, %r9      # n
	movq	%rdx, %r10     # A
	movq	%rcx, %r11     # B

	# Preload 1.0/3.0 into ymm0
	# Double: 0.333333333333333314829616256247390992939472198486328125
	# Hex: 3FD5555555555555
	movq	$0x3FD5555555555555, %rax
	movq	%rax, %xmm0
	vbroadcastsd	%xmm0, %ymm0

	# Main outer loop
	# r8 is the counter for tsteps
	cmpq	$0, %r8
	je	.L_done

.L_outer_loop:
	# --- Pass 1: B[1..n-2] from A ---
	
	# Calculate number of full AVX2 vectors
	# Elements to process: n - 2
	# Vector width: 8
	# We need to be careful with bounds.
	# For index i in [1, n-2]:
	#   B[i] = (A[i-1] + A[i] + A[i+1]) / 3
	# For a block of 8 starting at index s:
	#   We need A[s-1] ... A[s+8].
	#   Max index accessed in A is s+8.
	#   Must have s+8 < n  =>  s < n-8.
	#   We start at s=1.
	#   The vector loop processes s=1, 9, 17, ...
	#   Condition for vector block at s: s+8 < n.
	#   Let k be the number of blocks.
	#   The k-th block (0-indexed) starts at s = 1 + k*8.
	#   We need 1 + k*8 + 8 < n  =>  k*8 < n - 9  =>  k < (n-9)/8.
	#   Max k is floor((n-10)/8) if n>=10?
	#   Let's re-evaluate using pointer arithmetic which is safer.
	
	# Pointers:
	# src_ptr points to A[s]
	# dst_ptr points to B[s]
	# We load:
	#   vec_L: from A[s-1] (8 doubles: A[s-1]...A[s+6])
	#   vec_C: from A[s]   (8 doubles: A[s]...A[s+7])
	#   vec_R: from A[s+1] (8 doubles: A[s+1]...A[s+8])
	#   Result: (vec_L + vec_C + vec_R) / 3 stored to B[s]
	
	# Initial pointers:
	# s = 1
	# A[s-1] = A[0] -> r12 = r10
	# A[s]   = A[1] -> r13 = r10 + 8
	# A[s+1] = A[2] -> r14 = r10 + 16
	# B[s]   = B[1] -> r15 = r11 + 8
	
	movq	%r10, %r12     # r12 = &A[0]
	leaq	8(%r10), %r13  # r13 = &A[1]
	leaq	16(%r10), %r14 # r14 = &A[2]
	leaq	8(%r11), %r15  # r15 = &B[1]

	# Determine end of vector loop
	# We can continue as long as the next access A[s+8] is valid.
	# s+8 < n  =>  &(A[s+8]) < &A[n]
	# &A[s+8] is r14 + 8? No.
	# r14 points to A[s+1].
	# The last element loaded is A[s+8], which is at address &A[s+1] + 7*8 = r14 + 56.
	# Actually, easier: 
	# We need the address of A[s+8] to be < A+n.
	# A[s+8] is at r10 + s*8 + 8*8 = r10 + s*8 + 64.
	# In the loop, r13 points to A[s]. So A[s+8] is at r13 + 64.
	# Condition: r13 + 64 < r10 + n*8.
	
	# Let end_ptr = r10 + n*8
	leaq	(, %r9, 8), %rax
	addq	%r10, %rax     # rax = &A[n]
	
	# Loop while r13 + 64 < rax
	# i.e., r13 < rax - 64
	leaq	-64(%rax), %rax # rax = &A[n] - 64 = max valid address for r13?
	# If r13 points to A[s], we need A[s+8] valid.
	# Address of A[s+8] is r13 + 64.
	# We need r13 + 64 <= &A[n] - 8? No, just < &A[n].
	# So r13 < &A[n] - 64 is sufficient to guarantee r13+64 < &A[n].
	# Actually, if r13 + 64 < &A[n], then the load from r14 (which is r13+8) of 8 doubles
	# ends at r14 + 64 = r13 + 72.
	# Wait, vec_R is loaded from r14. r14 = r13 + 8.
	# vec_R loads 8 doubles starting at r14. Last address accessed is r14 + 56 = r13 + 64.
	# We need r13 + 64 < &A[n].
	# So condition: r13 < &A[n] - 64.
	
	# Let's use rax as the limit pointer for r13.
	leaq	-64(%rax), %rax # rax = limit for r13
	
	cmpq	%rax, %r13
	jge	.L_vec1_end

.L_vec1_loop:
	# Load L, C, R
	vmovupd	(%r12), %ymm1
	vmovupd	(%r13), %ymm2
	vmovupd	(%r14), %ymm3
	
	# Add
	vaddpd	%ymm1, %ymm2, %ymm4
	vaddpd	%ymm4, %ymm3, %ymm4
	
	# Multiply by 1/3
	vmulpd	%ymm0, %ymm4, %ymm4
	
	# Store
	vmovupd	%ymm4, (%r15)
	
	# Advance pointers
	addq	$64, %r12
	addq	$64, %r13
	addq	$64, %r14
	addq	$64, %r15
	
	cmpq	%rax, %r13
	jl	.L_vec1_loop
.L_vec1_end:

	# Scalar Tail for Pass 1
	# Continue while r13 < r10 + (n-1)*8
	# We need to process s such that s <= n-2.
	# r13 points to A[s].
	# Condition: s <= n-2  =>  A[s] <= A[n-2]
	# Address: r13 < &A[n-1]
	
	# Let limit_s = &A[n-1]
	leaq	(, %r9, 8), %rax
	addq	%r10, %rax     # rax = &A[n]
	leaq	-8(%rax), %rax # rax = &A[n-1]
	
	# Check if r13 < rax
	cmpq	%rax, %r13
	jge	.L_vec1_end_scalar

.L_scalar1_loop:
	# Load
	movsd	(%r12), %xmm1
	movsd	(%r13), %xmm2
	movsd	(%r14), %xmm3
	
	# Add
	addsd	%xmm1, %xmm2
	addsd	%xmm2, %xmm3
	
	# Mult
	mulsd	%xmm0, %xmm3
	
	# Store
	movsd	%xmm3, (%r15)
	
	# Advance
	addq	$8, %r12
	addq	$8, %r13
	addq	$8, %r14
	addq	$8, %r15
	
	cmpq	%rax, %r13
	jl	.L_scalar1_loop
.L_vec1_end_scalar:

	# --- Pass 2: A[1..n-2] from B ---
	# Swap roles: Source B, Dest A
	
	# Initial pointers:
	# s = 1
	# B[s-1] = B[0] -> r12 = r11
	# B[s]   = B[1] -> r13 = r11 + 8
	# B[s+1] = B[2] -> r14 = r11 + 16
	# A[s]   = A[1] -> r15 = r10 + 8
	
	movq	%r11, %r12     # r12 = &B[0]
	leaq	8(%r11), %r13  # r13 = &B[1]
	leaq	16(%r11), %r14 # r14 = &B[2]
	leaq	8(%r10), %r15  # r15 = &A[1]

	# Determine end of vector loop
	# Same logic: r13 < &B[n] - 64
	leaq	(, %r9, 8), %rax
	addq	%r11, %rax     # rax = &B[n]
	leaq	-64(%rax), %rax # rax = limit for r13
	
	cmpq	%rax, %r13
	jge	.L_vec2_end

.L_vec2_loop:
	vmovupd	(%r12), %ymm1
	vmovupd	(%r13), %ymm2
	vmovupd	(%r14), %ymm3
	
	vaddpd	%ymm1, %ymm2, %ymm4
	vaddpd	%ymm4, %ymm3, %ymm4
	vmulpd	%ymm0, %ymm4, %ymm4
	vmovupd	%ymm4, (%r15)
	
	addq	$64, %r12
	addq	$64, %r13
	addq	$64, %r14
	addq	$64, %r15
	
	cmpq	%rax, %r13
	jl	.L_vec2_loop
.L_vec2_end:

	# Scalar Tail for Pass 2
	# Limit: r13 < &B[n-1]
	leaq	(, %r9, 8), %rax
	addq	%r11, %rax     # rax = &B[n]
	leaq	-8(%rax), %rax # rax = &B[n-1]
	
	cmpq	%rax, %r13
	jge	.L_vec2_end_scalar

.L_scalar2_loop:
	movsd	(%r12), %xmm1
	movsd	(%r13), %xmm2
	movsd	(%r14), %xmm3
	
	addsd	%xmm1, %xmm2
	addsd	%xmm2, %xmm3
	mulsd	%xmm0, %xmm3
	movsd	%xmm3, (%r15)
	
	addq	$8, %r12
	addq	$8, %r13
	addq	$8, %r14
	addq	$8, %r15
	
	cmpq	%rax, %r13
	jl	.L_scalar2_loop
.L_vec2_end_scalar:

	# Decrement outer loop counter
	decq	%r8
	jnz	.L_outer_loop

.L_done:
	popq	%rbx
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	ret

	.section	.note.GNU-stack, "", @progbits
