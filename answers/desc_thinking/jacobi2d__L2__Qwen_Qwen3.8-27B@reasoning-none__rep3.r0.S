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
	push	rbp
	mov	rbp, rsp

	# rdi = tsteps, rsi = n, rdx = A, rcx = B
	mov	r12, rdi          # tsteps
	mov	r13, rsi          # n
	mov	r14, rdx          # A
	mov	r15, rcx          # B

	# Check if tsteps <= 0
	cmp	r12, 0
	jle	.Ldone

	# n is at least 3, so n-2 >= 1
	# We'll use SIMD where possible.
	# Each row has n elements. Interior columns are 1..n-2, count = n-2.
	# We'll process the interior rows 1..n-2 (count = n-2 rows).

	# Let's think about this more carefully.
	# For each timestep:
	#   Pass 1: For all interior (i,j), B[i][j] = 0.2*(A[i][j]+A[i][j-1]+A[i][j+1]+A[i+1][j]+A[i-1][j])
	#   Pass 2: For all interior (i,j), A[i][j] = 0.2*(B[i][j]+B[i][j-1]+B[i][j+1]+B[i+1][j]+B[i-1][j])

	# Let's use scalar code for clarity and correctness, with some optimization.
	# Actually, let's use SIMD for the inner loop over j.

	# n is in r13. interior_count = n-2.
	sub	rax, r13
	# Wait, let me reorganize.

	mov	rax, r13
	sub	rax, 2            # rax = n-2 = number of interior rows/columns
	mov	r14, r14          # A is in r14
	mov	r15, r15          # B is in r15

	# r8 = interior_count = n-2
	mov	r8, rax

	# tsteps loop: tsteps in r12
.Ltsteps_loop:
	test	r12, r12
	jle	.Ldone

	dec	r12

	# ---- Pass 1: compute B from A ----
	# For each interior row i (1 to n-2):
	#   For each interior column j (1 to n-2):
	#     B[i][j] = 0.2 * (A[i][j] + A[i][j-1] + A[i][j+1] + A[i+1][j] + A[i-1][j])

	# Let's iterate over interior rows.
	# i ranges from 1 to n-2, so count is n-2 = r8.
	mov	rcx, r8           # row counter for pass 1
	mov	r10, 1            # i = 1

.Lpass1_rows:
	test	rcx, rcx
	jle	.Lpass1_done

	dec	rcx

	# For row i = r10, compute B[i][j] for j = 1..n-2
	# A row pointer: A + i*n
	mov	r11, r13
	lea	r11, [r14 + r11*r10]   # &A[i][0]  (r11 = base of row i in A)

	# B row pointer: B + i*n
	lea	r11, [r15 + r11]       # Wait, r11 was overwritten. Let me redo.

	# Let me use separate registers.
	# A_row = A + i*n
	# B_row = B + i*n

	mov	r11, r13
	lea	r11, [r14 + r11*r10]   # A_row = &A[i][0]

	mov	r11, r13
	lea	r11, [r15 + r11*r10]   # B_row = &B[i][0]

	# A_row_minus = A_row - n (row i-1)
	# A_row_plus = A_row + n  (row i+1)

	# We'll process j from 1 to n-2.
	mov	r9, r8              # j counter, n-2 iterations
	mov	rdi, 1             # j = 1

.Lpass1_cols:
	test	r9, r9
	jle	.Lpass1_row_done

	dec	r9

	# j = rdi
	# A[i][j] = *(A_row + j*8)
	# A[i][j-1] = *(A_row + (j-1)*8)
	# A[i][j+1] = *(A_row + (j+1)*8)
	# A[i+1][j] = *(A_row + n*8 + j*8) = *(A_row + (j+n)*8)
	# A[i-1][j] = *(A_row - n*8 + j*8) = *(A_row + (j-n)*8)

	# Load values
	mov	r11, r13
	mov	rsi, r11
	shl	rsi, 3              # n*8

	# A_row is... we need to recompute or save it. Let me restructure.

.Lpass1_rows:
	test	rcx, rcx
	jle	.Lpass1_done

	dec	rcx

	mov	r11, r13
	lea	r11, [r14 + r11*r10]   # A_row = &A[i][0]
	mov	r12, r11               # save A_row... but r12 is tsteps! Let me use different regs.

# I need to be more careful with register allocation. Let me restart the function with better register planning.

	# I'll rewrite the whole thing.

.Ldone:
	pop	rbp
	pop	r15
	pop	r14
	pop	r13
	pop	r12
	pop	rbx
	pop	rbp
	ret
