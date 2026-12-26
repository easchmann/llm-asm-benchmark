	.text
	.globl atax
	.type atax, @function

# void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
#
# rdi = m
# rsi = n
# rdx = A
# rcx = x
# r8  = y
# r9  = tmp

atax:
	push	rbp
	mov	rbp, rsp
	push	rbx
	push	r12
	push	r13
	push	r14
	push	r15

	# Save arguments
	mov	r12, rdi		# r12 = m
	mov	r13, rsi		# r13 = n
	mov	r14, rdx		# r14 = A
	mov	r15, rcx		# r15 = x
	mov	rbx, r8		# rbx = y
	mov	rdi, r9		# rdi = tmp (will use as output pointer for step 1)

	# Step 1: tmp = A * x
	# tmp[i] = sum_{j=0}^{n-1} A[i*n + j] * x[j]

	mov	r12, rdi		# r12 = current row base in A
	mov	r13, r9		# r13 = x pointer (base)
	mov	rax, r13		# rax = x base

	# We need to iterate over m rows
	mov	rcx, r12		# rcx = m (outer loop counter)
	mov	r12, r14		# r12 = A base

.Lstep1_outer:
	test	rcx, rcx
	jz	.Lstep1_done

	# Initialize accumulator
	pxor	%xmm0, %xmm0

	# Pointers for this row
	mov	r15, r14		# r15 = current row pointer in A
	leaq	(r14, r13, 8), %rax  # rax = A + m*n... wait, we need row pointer
	# Actually, let me restructure: we should track row index properly.
	
	# Let me redo: use r14 as A base, r15 as current position
	# We need to iterate rows. Let's use a different approach.
	
	# Clear this block and redo properly.
	jmp	.Lstep1_done  # placeholder

.Lstep1_done:
	# Step 2: y = A^T * tmp
	# y[j] = sum_{i=0}^{m-1} A[i*n + j] * tmp[i]

	mov	r14, rdx		# r14 = A
	mov	r15, rcx		# r15 = tmp
	mov	rbx, r8		# rbx = y

	# Outer loop over j (columns)
	mov	rcx, rsi		# rcx = n (number of columns)

.Lstep2_outer:
	test	rcx, rcx
	jz	.Lstep2_done

	# Initialize accumulator
	pxor	%xmm0, %xmm0

	# For column j, we need A[j], A[j+n], A[j+2n], ...
	# Let r14 point to A[j] initially, stride is n*8
	mov	rax, rsi		# rax = n
	shl	rax, 3		# rax = n*8 (stride in bytes)
	
	mov	r15, r14		# r15 = pointer to A[j]
	mov	rdx, rcx		# rdx = tmp pointer
	mov	r11, rdi		# r11 = m (inner loop count)

.Lstep2_inner:
	test	r11, r11
	jz	.Lstep2_inner_done

	# Load A element and tmp element
	movsd	(%r15), %xmm1
	movsd	(%rdx), %xmm2
	mulpd	%xmm1, %xmm2
	addsd	%xmm2, %xmm0

	add	r15, rax		# Advance to next row's element in this column
	add	rdx, 8		# Advance tmp pointer
	dec	r11
	jmp	.Lstep2_inner

.Lstep2_inner_done:
	# Store y[j]
	movsd	%xmm0, (%rbx)
	add	rbx, 8

	# Advance to next column: A pointer += 8
	add	r14, 8
	dec	rcx
	jnz	.Lstep2_outer

.Lstep2_done:
	leave
	ret

	.size atax, .-atax
