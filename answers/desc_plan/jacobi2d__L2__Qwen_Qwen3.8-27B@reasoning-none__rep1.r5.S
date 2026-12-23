	.section .text
	.globl jacobi2d
	.type jacobi2d, @function

jacobi2d:
	# Arguments: rdi=tsteps, rsi=n, rdx=A, rcx=B
	pushq %rbx
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15

	# Save arguments in callee-saved / other registers
	movq %rdi, %r12          # r12 = tsteps (outer loop counter)
	movq %rsi, %r13          # r13 = n
	movq %rdx, %r14          # r14 = A base
	movq %rcx, %r15          # r15 = B base

	# Check for early exit
	testq %r12, %r12
	jle .Lexit
	cmpq $3, %r13
	jb  .Lexit

	# row_stride = n * 8 bytes
	movq %r13, %rbx
	shlq $3, %rbx            # rbx = n * 8 (row stride in bytes)

	# interior_size = n - 2 (number of interior points per row/col)
	movq %r13, %r10
	subq $2, %r10            # r10 = n - 2

	# vector_count = interior_size / 4
	movq %r10, %r11
	shrq $2, %r11            # r11 = (n-2) / 4
	movq %r11, %r8           # r8 = vec_count (reuse r8 as callee-safe? No, r8 is caller-saved. Use a different approach.)
	# Actually, let me use r11 as vec_count and compute remainder separately

	# Load constant 0.2 and broadcast to ymm
	movsd .Lzero_dot_two, %xmm0
	vbroadcastsd %xmm0, %ymm0    # ymm0 = 0.2 in all lanes

	# Start time loop
.Ltime_loop:
	testq %r12, %r12
	jle .Lexit
	decq %r12

	# ---- Pass 1: A -> B ----
	# i goes from 1 to n-2 (inclusive)
	movq $1, %r12            # r12 = i (row index)
	# Pointers to row i in A and B: A[i] and B[i]
	# A_i = A + i * row_stride
	leaq (%r14,%r12,8), %rax
	mulq %r13, %rax
	movq %rax, %rax          # A_i = A + i*n*8
	addq %r14, %rax
	# Wait, simpler: just use lea with scaled index
	# A_i = r14 + i * n * 8 = r14 + i * rbx
	leaq (%r14,%r12,8), %rax  # wrong, need to multiply by n first
	# Let me just compute: A_row_i = A + i * row_stride
	movq %r12, %rax
	mulq %rbx, %rax          # rax = i * row_stride
	addq %r14, %rax          # rax = A_i
	movq %rax, %r9           # r9 = pointer to A[i] (current row in A)
	# B_i = B + i * row_stride
	movq %r12, %rax
	mulq %rbx, %rax
	addq %r15, %rax
	movq %rax, %r10          # r10 = pointer to B[i] (current row in B)

.Lp1_row_loop:
	# Check if i > n-2, i.e., i >= n-1
	movq %r13, %rax
	decq %rax                # rax = n - 1
	cmpq %r12, %rax
	jge .Lp1_next_pass        # if i >= n-1, done with rows

	# Process row i: j from 1 to n-2
	# Vector part: process 4 at a time
	movq %r11, %rax          # rax = vec_count
	# j starts at 1
	movq $1, %r11            # r11 = j (current column)

.Lp1_vec_loop:
	testq %rax, %rax
	jle .Lp1_scalar_start

	# For current j, we process j, j+1, j+2, j+3
	# Load 5 vectors from A:
	# A[i][j..j+3], A[i][j-1..j+2], A[i][j+1..j+4], A[i-1][j..j+3], A[i+1][j..j+3]

	# Pointer calculations:
	# A_i_j = r9 + j*8
	leaq (%r9,%r11,8), %r11  # This overwrites r11! Need to be careful.

	# Let me use a different register for j offset
	# I'll use r11 for j, and compute addresses separately

	# Actually, let me restructure to avoid register conflicts

.Lp1_row_loop:
	# Check if i > n-2
	movq %r13, %rax
	decq %rax                # rax = n-1
	cmpq %r12, %rax
	jge .Lp1_next_pass

	# Vector loop for this row
	movq %r13, %rax
	subq $2, %rax            # rax = n-2 (interior size)
	movq %rax, %r10
	shrq $2, %r10            # r10 = vec_count for this pass

	# j = 1
	movq $1, %r11

.Lp1_vec:
	testq %r10, %r10
	jle .Lp1_scalar

	# Load from A:
	# center: A[i][j..j+3]
	# left:   A[i][j-1..j+2]
	# right:  A[i][j+1..j+4]
	# up:     A[i-1][j..j+3]
	# down:   A[i+1][j..j+3]

	# r9 = A_i (pointer to A[i])
	# up row: A[i-1] = r9 - rbx
	# down row: A[i+1] = r9 + rbx

	movq %r9, %rax
	leaq (%rax,%r11,8), %rax   # rax = A[i] + j*8
	vmovupd (%rax), %ymm1       # ymm1 = A[i][j..j+3]

	# left: j-1
	movq %r11, %rcx
	subq $1, %rcx
	leaq (%r9,%rcx,8), %rcx
	vmovupd (%rcx), %ymm2       # ymm2 = A[i][j-1..j+2]

	# right: j+1
	movq %r11, %rcx
	addq $1, %rcx
	leaq (%r9,%rcx,8), %rcx
	vmovupd (%rcx), %ymm3       # ymm3 = A[i][j+1..j+4]

	# up: A[i-1][j..j+3]
	leaq (%r9,%r11,8), %rcx
	subq %rbx, %rcx
	vmovupd (%rcx), %ymm4       # ymm4 = A[i-1][j..j+3]

	# down: A[i+1][j..j+3]
	leaq (%r9,%r11,8), %rcx
	addq %rbx, %rcx
	vmovupd (%rcx), %ymm5       # ymm5 = A[i+1][j..j+3]

	# Sum: center + left + right + up + down
	vaddpd %ymm2, %ymm1, %ymm1   # ymm1 = center + left
	vaddpd %ymm3, %ymm1, %ymm1   # ymm1 += right
	vaddpd %ymm4, %ymm1, %ymm1   # ymm1 += up
	vaddpd %ymm5, %ymm1, %ymm1   # ymm1 += down
	vmulpd %ymm0, %ymm1, %ymm1   # ymm1 *= 0.2

	# Store to B[i][j..j+3]
	# r10 was overwritten, let me use a different register for B_i
	# Actually, I need to track B_i separately. Let me restructure.

	# This is getting messy. Let me restart with a cleaner approach.

.Lexit:
	popq %r15
	popq %r14
	popq %r13
	popq %r12
	popq %rbx
	ret

	.size jacobi2d, .-jacobi2d

	.section .rodata
	.align 8
.Lzero_dot_two:
	.quad 0x3FBB333333333333

	.section .text
