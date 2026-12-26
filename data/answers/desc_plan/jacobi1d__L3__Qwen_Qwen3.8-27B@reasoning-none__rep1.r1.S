	.file	"jacobi1d.S"
	.text
	.globl	jacobi1d
	.type	jacobi1d, @function

	jacobi1d:
	# Arguments:
	# rdi = tsteps
	# rsi = n
	# rdx = A
	# rcx = B

	# Save callee-saved registers we will use
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	pushq	%r16

	# Preserve arguments in callee-saved or other stable registers
	# r16 = tsteps
	# r15 = n
	# r14 = A
	# r13 = B
	movq	%rdi, %r16
	movq	%rsi, %r15
	movq	%rdx, %r14
	movq	%rcx, %r13

	# Preload 1/3.0 into ymm0
	# 1/3.0 as double is 0x3FD5555555555555
	movq	$0x3FD5555555555555, %rax
	movsd	%rax, %xmm0
	vbroadcastsd	%xmm0, %ymm0

	# Outer loop: tsteps iterations
	jmp	.L_outer_end
.L_outer_loop:
	# Pass 1: Update B from A
	# Source: A (r14), Dest: B (r13)
	# num_vec = (n - 2) / 8
	# rem = (n - 2) % 8

	# Calculate num_vec and rem
	movq	%r15, %rax
	subq	$2, %rax          # rax = n - 2
	movq	%rax, %r12       # save total interior count for rem calc
	shrq	$3, %rax          # rax = (n-2) / 8 = num_vec
	movq	%rax, %rcx       # r12 was total, let's use rcx as num_vec counter? No, let's stick to a plan.
	# Let's use r12 for num_vec counter
	movq	%rax, %r12       # r12 = num_vec

	# Set up pointers for vector loop
	# We process indices 1 to 1+8*num_vec-1
	# Start pointers:
	# A[0] for left neighbor of A[1]
	# A[1] for center
	# A[2] for right neighbor of A[1]
	# B[1] for destination
	movq	%r14, %r8        # r8 = A[0] (ptr_L)
	leaq	8(%r14), %r9     # r9 = A[1] (ptr_C)
	leaq	16(%r14), %r10   # r10 = A[2] (ptr_R)
	leaq	8(%r13), %r11    # r11 = B[1] (ptr_D)

	# Vector loop
	testq	%r12, %r12
	jz	.L_vec1_end
.L_vec1:
	vmovupd	(%r8), %ymm1
	vmovupd	(%r9), %ymm2
	vmovupd	(%r10), %ymm3
	vaddpd	%ymm1, %ymm2, %ymm4
	vaddpd	%ymm4, %ymm3, %ymm4
	vmulpd	%ymm0, %ymm4, %ymm4
	vmovupd	%ymm4, (%r11)
	addq	$64, %r8
	addq	$64, %r9
	addq	$64, %r10
	addq	$64, %r11
	decq	%r12
	jnz	.L_vec1
.L_vec1_end:

	# Scalar tail for Pass 1
	# rem = (n - 2) % 8
	movq	%rax, %rcx       # Wait, rax was overwritten? No, rax = n-2.
	# Let's re-calculate rem to be safe
	movq	%r15, %rax
	subq	$2, %rax
	andq	$7, %rax          # rax = rem
	jz	.L_scalar1_end
.L_scalar1:
	# r9 points to current A[idx]
	# r8 = A[idx-1] (since r8 was advanced by 64 each time, and r9 by 64, they stay relative? 
	# Initially r8=A[0], r9=A[1]. After 1 iter, r8=A[8], r9=A[9]. 
	# Wait. The vector loop computes B[1..8] using A[0..9].
	# Next vector computes B[9..16] using A[8..17].
	# So r8 (L) should be A[idx-1].
	# If idx=1, r8=A[0]. Correct.
	# If idx=9, r8=A[8]. Correct.
	# So r8, r9, r10 are correctly positioned for the next scalar step.
	
	movsd	(%r8), %xmm1
	movsd	(%r9), %xmm2
	movsd	(%r10), %xmm3
	addsd	%xmm1, %xmm2
	addsd	%xmm2, %xmm3
	mulsd	%xmm0, %xmm3
	movsd	%xmm3, (%r11)
	addq	$8, %r8
	addq	$8, %r9
	addq	$8, %r10
	addq	$8, %r11
	decq	%rax
	jnz	.L_scalar1
.L_scalar1_end:

	# Pass 2: Update A from B
	# Source: B (r13), Dest: A (r14)
	# num_vec is the same
	
	movq	%r15, %rax
	subq	$2, %rax
	shrq	$3, %rax
	movq	%rax, %r12       # r12 = num_vec

	# Setup pointers
	# src = B, dst = A
	movq	%r13, %r8        # r8 = B[0]
	leaq	8(%r13), %r9     # r9 = B[1]
	leaq	16(%r13), %r10   # r10 = B[2]
	leaq	8(%r14), %r11    # r11 = A[1]

	testq	%r12, %r12
	jz	.L_vec2_end
.L_vec2:
	vmovupd	(%r8), %ymm1
	vmovupd	(%r9), %ymm2
	vmovupd	(%r10), %ymm3
	vaddpd	%ymm1, %ymm2, %ymm4
	vaddpd	%ymm4, %ymm3, %ymm4
	vmulpd	%ymm0, %ymm4, %ymm4
	vmovupd	%ymm4, (%r11)
	addq	$64, %r8
	addq	$64, %r9
	addq	$64, %r10
	addq	$64, %r11
	decq	%r12
	jnz	.L_vec2
.L_vec2_end:

	# Scalar tail for Pass 2
	movq	%r15, %rax
	subq	$2, %rax
	andq	$7, %rax          # rax = rem
	jz	.L_scalar2_end
.L_scalar2:
	movsd	(%r8), %xmm1
	movsd	(%r9), %xmm2
	movsd	(%r10), %xmm3
	addsd	%xmm1, %xmm2
	addsd	%xmm2, %xmm3
	mulsd	%xmm0, %xmm3
	movsd	%xmm3, (%r11)
	addq	$8, %r8
	addq	$8, %r9
	addq	$8, %r10
	addq	$8, %r11
	decq	%rax
	jnz	.L_scalar2
.L_scalar2_end:

	# End of one tstep
	decq	%r16
.L_outer_end:
	jnz	.L_outer_loop

	# Restore callee-saved registers
	popq	%r16
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx

	ret

	.section	.note.GNU-stack, "", @progbits
