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

	# Save arguments in caller-saved registers we can use freely in loops
	# r8 = tsteps
	# r9 = n
	# r10 = A
	# r11 = B
	movq	%rdi, %r8
	movq	%rsi, %r9
	movq	%rdx, %r10
	movq	%rcx, %r11

	# Preload 1/3.0 into xmm0, broadcast to ymm0
	movsd	.LLC0(%rip), %xmm0
	vbroadcastsd	%xmm0, %ymm0

	# Outer loop: tsteps iterations
	# We use a count loop. r8 is tsteps.
	jmp	.L2
.L1:
	# Pass 1: Update B from A
	# Source: A (r10), Dest: B (r11)
	# We need to process interior elements 1 to n-2.
	# num_vec = (n - 2) / 8
	# rem = (n - 2) % 8
	
	# Calculate num_vec and rem
	movq	%r9, %rax
	subq	$2, %rax          # rax = n - 2
	movq	%rax, %rcx       # save total interior count for rem calc later
	shrq	$3, %rax          # rax = (n-2) / 8 = num_vec
	movq	%rax, %r12       # r12 = num_vec (loop counter for vector part)

	# Set up pointers for vector loop
	# src_ptr_L = A[0]
	# src_ptr_C = A[1]
	# src_ptr_R = A[2]
	# dst_ptr   = B[1]
	movq	%r10, %r13       # r13 = A[0]
	leaq	8(%r10), %r14    # r14 = A[1]
	leaq	16(%r10), %r15   # r15 = A[2]
	leaq	8(%r11), %rbx    # rbx = B[1]

	# Vector loop
	testq	%r12, %r12
	jz	.L4
.L3:
	vmovupd	(%r13), %ymm1
	vmovupd	(%r14), %ymm2
	vmovupd	(%r15), %ymm3
	vaddpd	%ymm1, %ymm2, %ymm4
	vaddpd	%ymm4, %ymm3, %ymm4
	vmulpd	%ymm0, %ymm4, %ymm4
	vmovupd	%ymm4, (%rbx)
	addq	$64, %r13
	addq	$64, %r14
	addq	$64, %r15
	addq	$64, %rbx
	decq	%r12
	jnz	.L3
.L4:
	# Scalar tail for Pass 1
	# rem = (n - 2) % 8
	movq	%rcx, %rax       # rax = n - 2
	andq	$7, %rax          # rax = rem
	jz	.L6
.L5:
	# r14 points to current A[idx]
	# r13 is stale, but we can derive neighbors
	# Actually, r14 is A[idx]. We need A[idx-1], A[idx], A[idx+1].
	# We can use the pointers we advanced.
	# r14 is at A[idx].
	# r15 is at A[idx+1]? Let's check.
	# Initially r15 = A[2]. After k vector iters, r15 = A[2 + 8k].
	# r14 = A[1 + 8k].
	# So r15 = r14 + 1? No, r15 = r14 + 1 element = r14 + 8 bytes.
	# So yes, r15 points to A[idx+1] where r14 points to A[idx].
	# And r13 = r14 - 1 element = r14 - 8 bytes.
	# So we can just use r13, r14, r15 as they are.
	
	movsd	(%r13), %xmm1
	movsd	(%r14), %xmm2
	movsd	(%r15), %xmm3
	addsd	%xmm1, %xmm2
	addsd	%xmm2, %xmm3
	mulsd	%xmm0, %xmm3
	movsd	%xmm3, (%rbx)
	addq	$8, %r13
	addq	$8, %r14
	addq	$8, %r15
	addq	$8, %rbx
	decq	%rax
	jnz	.L5
.L6:

	# Pass 2: Update A from B
	# Source: B (r11), Dest: A (r10)
	# Same logic, swap pointers.
	
	# num_vec is the same (based on n)
	movq	%r12, %rax       # reuse r12? No, r12 was decremented to 0.
	# Recalculate num_vec from n? Or we can just reuse the logic.
	# Let's recalculate to be safe and clean.
	movq	%r9, %rax
	subq	$2, %rax
	movq	%rax, %rcx
	shrq	$3, %rax
	movq	%rax, %r12

	# Setup pointers
	# src = B, dst = A
	movq	%r11, %r13       # r13 = B[0]
	leaq	8(%r11), %r14    # r14 = B[1]
	leaq	16(%r11), %r15   # r15 = B[2]
	leaq	8(%r10), %rbx    # rbx = A[1]

	testq	%r12, %r12
	jz	.L8
.L7:
	vmovupd	(%r13), %ymm1
	vmovupd	(%r14), %ymm2
	vmovupd	(%r15), %ymm3
	vaddpd	%ymm1, %ymm2, %ymm4
	vaddpd	%ymm4, %ymm3, %ymm4
	vmulpd	%ymm0, %ymm4, %ymm4
	vmovupd	%ymm4, (%rbx)
	addq	$64, %r13
	addq	$64, %r14
	addq	$64, %r15
	addq	$64, %rbx
	decq	%r12
	jnz	.L7
.L8:
	# Scalar tail for Pass 2
	movq	%rcx, %rax       # rax = n - 2
	andq	$7, %rax          # rax = rem
	jz	.L10
.L9:
	movsd	(%r13), %xmm1
	movsd	(%r14), %xmm2
	movsd	(%r15), %xmm3
	addsd	%xmm1, %xmm2
	addsd	%xmm2, %xmm3
	mulsd	%xmm0, %xmm3
	movsd	%xmm3, (%rbx)
	addq	$8, %r13
	addq	$8, %r14
	addq	$8, %r15
	addq	$8, %rbx
	decq	%rax
	jnz	.L9
.L10:

	# End of one tstep
	decq	%r8
.L2:
	jnz	.L1

	ret

.LLC0:
	.value	0x3fd5555555555555, 8 * 0

	.section	.note.GNU-stack, "", @progbits
