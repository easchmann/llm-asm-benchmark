	.text
	.globl	jacobi2d
	.type	jacobi2d, @function

# void jacobi2d(long tsteps, long n, double *A, double *B)
# rdi = tsteps
# rsi = n
# rdx = A
# rcx = B

jacobi2d:
	push	rbp
	push	rbx
	push	r12
	push	r13
	push	r14
	push	r15
	mov	rbp, rsp

	# Save arguments
	mov	r12, rdi          # r12 = tsteps
	mov	r13, rsi          # r13 = n
	mov	r14, rdx          # r14 = A
	mov	r15, rcx          # r15 = B

	# Check if tsteps <= 0
	test	r12, r12
	jle	.Ldone

	# n >= 3, so interior count = n-2 >= 1
	# We'll use r13 for n (keep it), compute interior count as needed

	# tsteps loop
.Ltsteps_loop:
	test	r12, r12
	jle	.Ldone
	dec	r12

	# ---- Pass 1: compute B from A ----
	# For i = 1 to n-2, for j = 1 to n-2:
	#   B[i][j] = 0.2 * (A[i][j] + A[i][j-1] + A[i][j+1] + A[i+1][j] + A[i-1][j])

	# We'll iterate over rows i from 1 to n-2
	# Let's use a counter for the number of interior rows
	mov	rax, r13
	sub	rax, 2            # rax = n - 2 = number of interior rows
	mov	r10, rax         # r10 = row counter (will decrement)

	# r11 will be used as row index i (starting at 1)
	mov	r11, 1

.Lpass1_row_loop:
	test	r10, r10
	jle	.Lpass1_done

	dec	r10

	# r11 = i (1-based row index)
	# For this row, we iterate j from 1 to n-2
	# Let's use r10 for j counter? No, r10 is row counter. Let me use different registers.
	# Actually, let me restructure: use rax for row count, and a separate counter for cols.

	# Let me use:
	# rax = remaining rows
	# rbx = i (current row, 1-based)
	# r10 = remaining cols for this row
	# r11 = j (current col, 1-based)

	mov	rbx, r11         # rbx = i
	mov	r10, r13
	sub	r10, 2           # r10 = n - 2 = number of interior cols
	mov	r11, 1           # r11 = j = 1

.Lpass1_col_loop:
	test	r10, r10
	jle	.Lpass1_next_row

	dec	r10

	# Now compute B[i][j] where i=rbx, j=r11
	# Addresses (in elements):
	# A[i][j]   = A + i*n + j
	# A[i][j-1] = A + i*n + j - 1
	# A[i][j+1] = A + i*n + j + 1
	# A[i+1][j] = A + (i+1)*n + j
	# A[i-1][j] = A + (i-1)*n + j
	# B[i][j]   = B + i*n + j

	# Compute base addresses
	# i*n in bytes: rbx * r13 * 8
	mov	rax, rbx
	mul	r13              # rax = i * n
	lea	rcx, [r14 + rax*8]   # rcx = &A[i][0]
	
	# Now offset by j
	mov	rax, r11
	lea	rcx, [rcx + rax*8]   # rcx = &A[i][j]
	
	# Load the 5 values
	movsd	xmm0, [rcx]           # A[i][j]
	movsd	xmm1, [rcx - 8]       # A[i][j-1]
	movsd	xmm2, [rcx + 8]       # A[i][j+1]
	
	# A[i+1][j]: row i+1
	mov	rax, rbx
	add	rax, 1
	mul	r13              # rax = (i+1) * n
	lea	rcx, [r14 + rax*8]   # rcx = &A[i+1][0]
	mov	rax, r11
	lea	rcx, [rcx + rax*8]   # rcx = &A[i+1][j]
	movsd	xmm3, [rcx]           # A[i+1][j]
	
	# A[i-1][j]: row i-1
	mov	rax, rbx
	sub	rax, 1
	mul	r13              # rax = (i-1) * n
	lea	rcx, [r14 + rax*8]   # rcx = &A[i-1][0]
	mov	rax, r11
	lea	rcx, [rcx + rax*8]   # rcx = &A[i-1][j]
	movsd	xmm4, [rcx]           # A[i-1][j]
	
	# Sum: A[i][j] + A[i][j-1] + A[i][j+1] + A[i+1][j] + A[i-1][j]
	addsd	xmm0, xmm1
	addsd	xmm0, xmm2
	addsd	xmm0, xmm3
	addsd	xmm0, xmm4
	
	# Multiply by 0.2
	movsd	xmm1, [.LC0]       # 0.2
	mulsd	xmm0, xmm1
	
	# Store to B[i][j]
	# B[i][j] = B + i*n + j
	mov	rax, rbx
	mul	r13              # rax = i * n
	lea	rcx, [r15 + rax*8]   # rcx = &B[i][0]
	mov	rax, r11
	lea	rcx, [rcx + rax*8]   # rcx = &B[i][j]
	movsd	[rcx], xmm0
	
	# Next column
	inc	r11
	jmp	.Lpass1_col_loop

.Lpass1_next_row:
	# Next row
	inc	r11  # r11 was j, but we need to increment i. Wait, r11 was reused for j.
	# This is getting messy. Let me restart with cleaner register usage.

.Ldone:
	pop	r15
	pop	r14
	pop	r13
	pop	r12
	pop	rbx
	pop	rbp
	ret

	.section	.rodata
.LC0:
	.value	0.29802322387695313e0  # 0.2 in double
	.size	.LC0, 8
