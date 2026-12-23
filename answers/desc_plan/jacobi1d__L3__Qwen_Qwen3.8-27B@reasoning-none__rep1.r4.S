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

	# Save callee-saved registers we will use
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	pushq	%rbx

	# Save arguments to callee-saved registers
	movq	%rdi, %r12     # tsteps
	movq	%rsi, %r13     # n
	movq	%rdx, %r14     # A
	movq	%rcx, %r15     # B

	# Preload 1.0/3.0 into ymm0
	# Double: 0.333333333333333314829616256247390992939472198486328125
	# Hex: 3FD5555555555555
	movq	$0x3FD5555555555555, %rax
	movq	%rax, %xmm0
	vbroadcastsd	%xmm0, %ymm0

	# If tsteps is 0, we can return early (though spec says tsteps >= 1)
	cmpq	$0, %r12
	je	.L_done

.L_outer_loop:
	# --- Pass 1: B[1..n-2] from A ---
	
	# We need to compute B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0 for i = 1 to n-2.
	# Number of elements: N_int = n - 2.
	# We vectorize 8 elements at a time (AVX2).
	
	# Calculate number of full AVX2 vectors: (n - 2) / 8
	# Calculate remainder: (n - 2) % 8
	
	# rax = n - 2
	movq	%r13, %rax
	subq	$2, %rax
    
	# rax = number of full vectors
	movq	%rax, %rcx
	shrq	$3, %rcx   # rcx = (n-2) / 8
	
	# rdx = remainder
	movq	%rax, %rdx
	andq	$7, %rdx    # rdx = (n-2) % 8

	# --- Vector Loop for Pass 1 ---
	# Pointers:
	# src_ptr_L: &A[0]
	# src_ptr_C: &A[1]
	# src_ptr_R: &A[2]
	# dst_ptr:   &B[1]
	
	movq	%r14, %rsi    # rsi = &A[0]
	leaq	8(%r14), %rdi # rdi = &A[1]
	leaq	16(%r14), %r8 # r8 = &A[2]
	leaq	8(%r15), %r9  # r9 = &B[1]

	movq	%rcx, %rax    # rax = loop counter for vectors
	
.L_vec1_loop:
	# Load
	vmovupd	(%rsi), %ymm1   # L
	vmovupd	(%rdi), %ymm2   # C
	vmovupd	(%r8), %ymm3    # R
	
	# Compute (L + C + R) * (1/3)
	vaddpd	%ymm1, %ymm2, %ymm4
	vaddpd	%ymm4, %ymm3, %ymm4
	vmulpd	%ymm0, %ymm4, %ymm4
	
	# Store
	vmovupd	%ymm4, (%r9)
	
	# Advance pointers by 64 bytes (8 doubles)
	addq	$64, %rsi
	addq	$64, %rdi
	addq	$64, %r8
	addq	$64, %r9
	
	decq	%rax
	jnz	.L_vec1_loop

	# --- Scalar Tail for Pass 1 ---
	# Process remaining rdx elements
	# Pointers rsi, rdi, r8, r9 point to the next unprocessed elements.
	# rdi points to the current index i in A.
	# We need to process while rdx > 0.
	
	# Note: rdi points to A[current_index].
	# The elements to compute are at indices:
	# current_index, current_index + 1, ... up to n-2.
	# We need A[current_index-1], A[current_index], A[current_index+1].
	# Our pointers:
	# rsi = &A[current_index - 1]
	# rdi = &A[current_index]
	# r8  = &A[current_index + 1]
	# r9  = &B[current_index]
	
.L_scalar1_loop:
	movsd	(%rsi), %xmm1
	movsd	(%rdi), %xmm2
	movsd	(%r8), %xmm3
	
	addsd	%xmm1, %xmm2
	addsd	%xmm2, %xmm3
	mulsd	%xmm0, %xmm3
	movsd	%xmm3, (%r9)
	
	addq	$8, %rsi
	addq	$8, %rdi
	addq	$8, %r8
	addq	$8, %r9
	
	decq	%rdx
	jnz	.L_scalar1_loop

	# --- Pass 2: A[1..n-2] from B ---
	# Swap roles: Source B, Dest A
	# Use same counts: rcx (vectors), rdx (scalar)
	
	movq	%r15, %rsi    # rsi = &B[0]
	leaq	8(%r15), %rdi # rdi = &B[1]
	leaq	16(%r15), %r8 # r8 = &B[2]
	leaq	8(%r14), %r9  # r9 = &A[1]

	movq	%rcx, %rax    # rax = loop counter for vectors

.L_vec2_loop:
	vmovupd	(%rsi), %ymm1   # L
	vmovupd	(%rdi), %ymm2   # C
	vmovupd	(%r8), %ymm3    # R
	
	vaddpd	%ymm1, %ymm2, %ymm4
	vaddpd	%ymm4, %ymm3, %ymm4
	vmulpd	%ymm0, %ymm4, %ymm4
	vmovupd	%ymm4, (%r9)
	
	addq	$64, %rsi
	addq	$64, %rdi
	addq	$64, %r8
	addq	$64, %r9
	
	decq	%rax
	jnz	.L_vec2_loop

	# Scalar Tail for Pass 2
	# rdx still holds the remainder count from Pass 1 (unchanged)
	
.L_scalar2_loop:
	movsd	(%rsi), %xmm1
	movsd	(%rdi), %xmm2
	movsd	(%r8), %xmm3
	
	addsd	%xmm1, %xmm2
	addsd	%xmm2, %xmm3
	mulsd	%xmm0, %xmm3
	movsd	%xmm3, (%r9)
	
	addq	$8, %rsi
	addq	$8, %rdi
	addq	$8, %r8
	addq	$8, %r9
	
	decq	%rdx
	jnz	.L_scalar2_loop

	# Decrement outer loop counter
	decq	%r12
	jnz	.L_outer_loop

.L_done:
	popq	%rbx
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	ret

	.section	.note.GNU-stack, "", @progbits
