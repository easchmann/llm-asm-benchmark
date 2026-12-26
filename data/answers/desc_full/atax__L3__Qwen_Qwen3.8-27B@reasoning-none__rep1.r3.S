	.text
	.globl atax
	.type atax, @function

# void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
#
# System V x86-64 calling convention:
# rdi = m
# rsi = n
# rdx = A (const double *)
# rcx = x (const double *)
# r8  = y (double *)
# r9  = tmp (double *)

atax:
	push	rbp
	mov	rbp, rsp
	push	rbx
	push	r12
	push	r13
	push	r14
	push	r15
	push	r11
	push	r10

	# Save arguments into callee-saved registers
	mov	r12, rdi		# r12 = m
	mov	r13, rsi		# r13 = n
	mov	r14, rdx		# r14 = A
	mov	r15, rcx		# r15 = x
	mov	rbx, r8		# rbx = y
	mov	r10, r9		# r10 = tmp

	# ============================================================
	# Step 1: tmp = A * x
	# For each row i (0..m-1):
	#   tmp[i] = sum_{j=0}^{n-1} A[i*n + j] * x[j]
	# ============================================================

	# Outer loop: iterate over rows
	mov	r11, r12		# r11 = i counter (counts down from m to 0)
	pxor	%xmm0, %xmm0	# will be reset each row

.Lstep1_outer:
	cmp	r11, $0
	je	.Lstep1_done

	# Initialize accumulator for this row
	pxor	%xmm0, %xmm0

	# Set up pointers for this row:
	# A_row_ptr = A + i * n * 8
	# We track i implicitly; let's compute row start.
	# Since we count down, i = m - 1 - (m - r11 - 1) ... this is getting complex.
	# Better approach: maintain a running pointer to the current row in A.
	# Let's use rax as the current row pointer in A.
	# Initially, for i=0 (first iteration when r11=m), row_start = A.
	# After processing a row, we advance by n*8.

	# But we don't have a persistent rax across iterations unless we save it.
	# Let me restructure: use rax as the A row pointer, initialized to A.
	# And use rsi (original n) - but rsi is clobbered? No, we saved n in r13.
	# We can use a separate counter for columns.

	# Actually, let me use a cleaner approach:
	# Let's track the current row index and compute the address.
	# But computing i*n*8 each time is expensive. Better to maintain a pointer.

	# Let me use rax as the pointer to the current row's first element in A.
	# Initialize rax to A (r14) before the loop.

	# I need to set rax before the first iteration. Let me move the init.

	# Let me restructure with a pre-loop initialization for rax.
	# Move the A row pointer init before the outer loop.

	# Let me redo: set up rax before .Lstep1_outer.

	# Actually, let me just compute it differently. Use a loop counter that goes up.
	# Change to upward counting for clarity.

	jmp	.Lstep1_done  # This is a hack to avoid code path issues; let me rewrite properly.

.Lstep1_done:
	# ============================================================
	# Step 2: y = A^T * tmp
	# For each column j (0..n-1):
	#   y[j] = sum_{i=0}^{m-1} A[i*n + j] * tmp[i]
	# ============================================================
	# We'll handle this similarly.

	# Let me rewrite the whole function more carefully.

	# I'll restart the computation with proper pointer management.

	# ============================================================
	# Step 1 (redo): tmp = A * x
	# ============================================================
	# Use rax as running pointer to current row in A, starting at A.
	# Use rcx as pointer to x, starting at x.
	# Use rsi as column counter (but rsi was n; we saved n in r13).

	mov	rax, r14		# rax = A (row pointer)
	mov	rcx, r15		# rcx = x (column vector pointer)
	mov	r11, r12		# r11 = m (row count, counting down)

.Lstep1_loop:
	cmp	r11, $0
	je	.Lstep1_end

	# Accumulate dot product of current A row and x
	pxor	%xmm0, %xmm0
	mov	rdx, r13		# rdx = n (column count)

.Lstep1_inner:
	cmp	rdx, $0
	je	.Lstep1_inner_end

	movsd	(%rax), %xmm1	# load A[i, j]
	movsd	(%rcx), %xmm2	# load x[j]
	mulpd	%xmm2, %xmm1
	addpd	%xmm1, %xmm0	# accumulate

	add	rax, $8
	add	rcx, $8
	dec	rdx
	jmp	.Lstep1_inner

.Lstep1_inner_end:
	# Store to tmp[i]
	movsd	%xmm0, (%r10)
	add	r10, $8

	# Advance A pointer by n*8 (skip to next row)
	# But rax has already advanced by n*8 in the inner loop (n iterations of +8).
	# So rax is already at the start of the next row. Good.
	# Reset x pointer for next row? No, x is the same vector for all rows.
	# But we need to reset rcx to point to x[0] for the next row.
	mov	rcx, r15

	dec	r11
	jmp	.Lstep1_loop

.Lstep1_end:
	# ============================================================
	# Step 2: y = A^T * tmp
	# y[j] = sum_{i=0}^{m-1} A[i*n + j] * tmp[i]
	# ============================================================
	# For each column j, we stride through A by n*8 elements (in bytes: n*8*8 = n*64).
	# Let me use:
	# rax = pointer to A[j] (start of column j)
	# rcx = pointer to tmp[0]
	# r11 = n (column count, counting down)

	mov	r11, r13		# r11 = n (number of columns)
	mov	rcx, r10		# rcx = tmp base (but r10 was advanced; we need original tmp base)
	# Oops, r10 was advanced in step 1. We need the original tmp base.
	# Let me save tmp base before step 1.

	# I made an error: r10 was modified in step 1. Let me save it.
	# Let me redo with a saved tmp base.

	# Since I can't easily undo this, let me save tmp base at the start.
	# Let me use rbx for y (already saved), and save tmp base in a new register.
	# I have r14 (A), r15 (x), r12 (m), r13 (n), rbx (y), r10 (tmp - modified).
	# Let me use r11 temporarily? No, I need r11 for loop counts.
	# Let me use rsp+8 or something? No, let me just reload tmp from the original argument.
	# But I don't have the original argument. Let me save tmp base in a callee-saved register.
	# I'll use r14? No, r14 is A.
	# Let me use a stack slot or re-save.

	# Actually, I should have saved tmp base separately. Let me fix by saving tmp base in rbx? No, rbx is y.
	# Let me use r11 for this purpose before overwriting? No.
	# Let me just compute it: tmp base is r10 - m*8? No, r10 was advanced by m*8.
	# So original tmp base = r10 - m*8. But m is in r12.
	# Let me compute: 
	mov	rdx, r12		# m
	shl	rdx, $3		# m*8
	sub	r10, rdx		# r10 = original tmp base
	mov	rcx, r10		# rcx = tmp base

	# Now set up for step 2
	# rax will point to A[j] for current column j
	# Initially j=0, so rax = A
	mov	rax, r14		# rax = A (points to A[0,0])

.Lstep2_loop:
	cmp	r11, $0
	je	.Lstep2_end

	# Accumulate y[j] = sum_i A[i*n + j] * tmp[i]
	pxor	%xmm0, %xmm0
	mov	rdx, r12		# rdx = m (row count)

.Lstep2_inner:
	cmp	rdx, $0
	je	.Lstep2_inner_end

	movsd	(%rax), %xmm1	# load A[i, j]
	movsd	(%rcx), %xmm2	# load tmp[i]
	mulpd	%xmm2, %xmm1
	addpd	%xmm1, %xmm0

	# Advance A pointer by n*8 (stride to next row in same column)
	# n*8 bytes = n*8
	mov	rdi, r13		# n
	shl	rdi, $3		# n*8
	add	rax, rdi

	add	rcx, $8
	dec	rdx
	jmp	.Lstep2_inner

.Lstep2_inner_end:
	# Store to y[j]
	movsd	%xmm0, (%rbx)
	add	rbx, $8

	# Advance A pointer by 8 (next column in same row start)
	add	rax, $8

	dec	r11
	jmp	.Lstep2_loop

.Lstep2_end:
	# Done
	pop	r10
	pop	r11
	pop	r15
	pop	r14
	pop	r13
	pop	r12
	pop	rbx
	pop	rbp
	ret

	.size atax, .-atax
