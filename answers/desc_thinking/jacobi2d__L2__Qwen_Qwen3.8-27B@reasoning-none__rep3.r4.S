	.text
	.globl	jacobi2d
	.type	jacobi2d, @function

# void jacobi2d(long tsteps, long n, double *A, double *B)
# System V calling convention:
#   rdi = tsteps
#   rsi = n
#   rdx = A
#   rcx = B

jacobi2d:
	push	rbp
	push	rbx
	push	r12
	push	r13
	push	r14
	push	r15
	mov	rbp, rsp

	# Save arguments to callee-saved registers
	mov	r12, rdi		# r12 = tsteps
	mov	r13, rsi		# r13 = n
	mov	r14, rdx		# r14 = A
	mov	r15, rcx		# r15 = B

	# Check if tsteps <= 0
	cmp	r12, 0
	jle	.Ldone

	# Pre-compute 0.2 in xmm0
	movsd	xmm0, .LC0(%rip)	# xmm0 = 0.2

.Ltsteps_loop:
	# r12 = remaining tsteps
	cmp	r12, 0
	jle	.Ldone
	dec	r12

	# r13 = n
	# Number of interior rows/cols = n - 2
	mov	rax, r13
	sub	rax, 2		# rax = interior count = n - 2

	# ---- Pass 1: B from A ----
	mov	rbx, rax		# rbx = remaining interior rows (i loop)
	mov	r11, 1		# r11 = i, starting at 1

.Lpass1_row_loop:
	cmp	rbx, 0
	jle	.Lpass1_done

	dec	rbx

	# r11 = i (1-based)
	# Set up column loop
	mov	r10, rax		# r10 = remaining interior cols (j loop)
	mov	r8, 1		# r8 = j, starting at 1

.Lpass1_col_loop:
	cmp	r10, 0
	jle	.Lpass1_next_row
	dec	r10

	# r11 = i, r8 = j (1-based)
	# Compute addresses:
	# A[i][j]   = A + (i*n + j) * 8
	# A[i][j-1] = A + (i*n + j - 1) * 8
	# A[i][j+1] = A + (i*n + j + 1) * 8
	# A[i+1][j] = A + ((i+1)*n + j) * 8
	# A[i-1][j] = A + ((i-1)*n + j) * 8
	# B[i][j]   = B + (i*n + j) * 8

	# Compute i*n in 64-bit
	mov	rax, r11
	imul	rax, r13		# rax = i * n

	# A[i][j] offset = (i*n + j) * 8
	lea	rcx, [r14 + rax*8 + r8*8]	# rcx = &A[i][j]

	# Load 5 values
	movsd	xmm1, [rcx]		# A[i][j]
	movsd	xmm2, [rcx - 8]		# A[i][j-1]
	movsd	xmm3, [rcx + 8]		# A[i][j+1]

	# A[i+1][j]: (i+1)*n + j
	mov	rax, r11
	add	rax, 1
	imul	rax, r13		# rax = (i+1) * n
	lea	rcx, [r14 + rax*8 + r8*8]	# &A[i+1][j]
	movsd	xmm4, [rcx]		# A[i+1][j]

	# A[i-1][j]: (i-1)*n + j
	mov	rax, r11
	sub	rax, 1
	imul	rax, r13		# rax = (i-1) * n
	lea	rcx, [r14 + rax*8 + r8*8]	# &A[i-1][j]
	movsd	xmm5, [rcx]		# A[i-1][j]

	# Sum: A[i][j] + A[i][j-1] + A[i][j+1] + A[i+1][j] + A[i-1][j]
	addsd	xmm1, xmm2
	addsd	xmm1, xmm3
	addsd	xmm1, xmm4
	addsd	xmm1, xmm5

	# Multiply by 0.2
	mulsd	xmm1, xmm0		# xmm1 = 0.2 * sum

	# Store to B[i][j]
	mov	rax, r11
	imul	rax, r13		# rax = i * n
	lea	rcx, [r15 + rax*8 + r8*8]	# &B[i][j]
	movsd	[rcx], xmm1

	# Next column
	inc	r8
	jmp	.Lpass1_col_loop

.Lpass1_next_row:
	# Next row
	inc	r11
	jmp	.Lpass1_row_loop

.Lpass1_done:
	# ---- Pass 2: A from B ----
	mov	rbx, rax		# rbx = remaining interior rows (n-2)
	mov	r11, 1		# r11 = i, starting at 1

.Lpass2_row_loop:
	cmp	rbx, 0
	jle	.Lpass2_done
	dec	rbx

	# r11 = i (1-based)
	# Set up column loop
	mov	r10, rax		# r10 = remaining interior cols (j loop)
	mov	r8, 1		# r8 = j, starting at 1

.Lpass2_col_loop:
	cmp	r10, 0
	jle	.Lpass2_next_row
	dec	r10

	# r11 = i, r8 = j (1-based)
	# Compute addresses in B:
	# B[i][j]   = B + (i*n + j) * 8
	# B[i][j-1] = B + (i*n + j - 1) * 8
	# B[i][j+1] = B + (i*n + j + 1) * 8
	# B[i+1][j] = B + ((i+1)*n + j) * 8
	# B[i-1][j] = B + ((i-1)*n + j) * 8
	# A[i][j]   = A + (i*n + j) * 8

	# B[i][j] offset
	mov	rax, r11
	imul	rax, r13		# rax = i * n
	lea	rcx, [r15 + rax*8 + r8*8]	# rcx = &B[i][j]

	# Load 5 values from B
	movsd	xmm1, [rcx]		# B[i][j]
	movsd	xmm2, [rcx - 8]		# B[i][j-1]
	movsd	xmm3, [rcx + 8]		# B[i][j+1]

	# B[i+1][j]
	mov	rax, r11
	add	rax, 1
	imul	rax, r13		# rax = (i+1) * n
	lea	rcx, [r15 + rax*8 + r8*8]	# &B[i+1][j]
	movsd	xmm4, [rcx]		# B[i+1][j]

	# B[i-1][j]
	mov	rax, r11
	sub	rax, 1
	imul	rax, r13		# rax = (i-1) * n
	lea	rcx, [r15 + rax*8 + r8*8]	# &B[i-1][j]
	movsd	xmm5, [rcx]		# B[i-1][j]

	# Sum: B[i][j] + B[i][j-1] + B[i][j+1] + B[i+1][j] + B[i-1][j]
	addsd	xmm1, xmm2
	addsd	xmm1, xmm3
	addsd	xmm1, xmm4
	addsd	xmm1, xmm5

	# Multiply by 0.2
	mulsd	xmm1, xmm0		# xmm1 = 0.2 * sum

	# Store to A[i][j]
	mov	rax, r11
	imul	rax, r13		# rax = i * n
	lea	rcx, [r14 + rax*8 + r8*8]	# &A[i][j]
	movsd	[rcx], xmm1

	# Next column
	inc	r8
	jmp	.Lpass2_col_loop

.Lpass2_next_row:
	# Next row
	inc	r11
	jmp	.Lpass2_row_loop

.Lpass2_done:
	# End of both passes for this timestep
	jmp	.Ltsteps_loop

.Ldone:
	pop	r15
	pop	r14
	pop	r13
	pop	r12
	pop	rbx
	pop	rbp
	ret

	.section	.rodata
	.align 8
.LC0:
	.long	0x2086a091	# Low 32 bits of 0.2
	.long	0x3fdc		# High 32 bits of 0.2
	.size	.LC0, 8
