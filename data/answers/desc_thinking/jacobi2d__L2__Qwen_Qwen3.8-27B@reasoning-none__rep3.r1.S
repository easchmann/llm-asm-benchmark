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
	mov	r12, rdi          # tsteps
	mov	r13, rsi          # n
	mov	r14, rdx          # A
	mov	r15, rcx          # B

	# Check if tsteps <= 0
	test	r12, r12
	jle	.Ldone

	# n >= 3, so interior count = n-2 >= 1
	sub	r13, 2            # r13 = n-2 = interior_count

.Ltsteps_loop:
	test	r12, r12
	jle	.Ldone
	dec	r12

	# ---- Pass 1: compute B from A ----
	# For i = 1 to n-2 (interior rows), for j = 1 to n-2 (interior cols):
	#   B[i][j] = 0.2 * (A[i][j] + A[i][j-1] + A[i][j+1] + A[i+1][j] + A[i-1][j])

	mov	rax, r13          # rax = interior_count (for row loop)
	mov	r10, 1            # i = 1

.Lpass1_row_loop:
	test	rax, rax
	jle	.Lpass1_done

	dec	rax

	# r10 = i (current row index, 1-based)
	# A_row_i = A + i*n (in bytes: A + i*n*8)
	# But we need row index for address calculation.
	# Let's use 0-based row index internally.
	# i ranges from 1 to n-2 (1-based), so 0-based row index r = i-1? 
	# Actually, let's just use i directly as the row number (1-based).
	# A[i][j] is at A + i*n + j (in elements), which is A + (i*n+j)*8 in bytes.
	# For row i, the start of the row in A is A + i*n*8.

	# Compute pointer to A[i][0]
	mov	r11, r13          # r13 = n-2, but we need n. Wait, we overwrote r13.
	# Oops, r13 was overwritten with n-2. Let's save n first.

	# Let me restart the register allocation.

.Lpass1_row_loop:
	test	rax, rax
	jle	.Lpass1_done
	dec	rax
	mov	r10, 1            # i = 1

.Lpass1_row_loop:
	test	rax, rax
	jle	.Lpass1_done
	dec	rax
	mov	r10, 1            # i = 1

.Ldone:
	pop	r15
	pop	r14
	pop	r13
	pop	r12
	pop	rbx
	pop	rbp
	ret
