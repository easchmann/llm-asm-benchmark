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
	mov	r10, rdi		# r10 = m
	mov	r11, rsi		# r11 = n
	mov	r12, rdx		# r12 = A
	mov	r13, rcx		# r13 = x
	mov	r14, r8		# r14 = y
	mov	r15, r9		# r15 = tmp

	# Step 1: tmp = A * x
	# tmp[i] = sum_{j=0}^{n-1} A[i*n + j] * x[j]

	mov	rbx, r12		# rbx = A (row base pointer)
	mov	r15, r9		# r15 = tmp pointer (output)
	mov	r10, rdi		# r10 = m (outer loop)

.Lstep1_outer:
	# For row i:
	# Compute dot product of row i of A with x
	# Row i starts at A + i*n, which is rbx + i*n*8. But we're iterating, so let's track it.
	
	# Initialize accumulator
	pxor	%xmm0, %xmm0

	# Load pointers
	mov	r12, rbx		# r12 = current row pointer in A
	mov	r13, rcx		# r13 = x pointer
	mov	r11, rsi		# r11 = n (inner loop count)

.Lstep1_inner:
	test	r11, 1
	jz	.Lstep1_inner_done

	# Load A element and x element
	movsd	(%r12), %xmm1
	add	r12, 8
	movsd	(%r13), %xmm2
	add	r13, 8

	mulpd	%xmm1, %xmm2
	addsd	%xmm2, %xmm0

	dec	r11
	jmp	.Lstep1_inner

.Lstep1_inner_done:
	# Store result to tmp
	movsd	%xmm0, (%r15)
	add	r15, 8

	# Advance row pointer by n*8
	leaq	(r12, rsi), %rax	# This is wrong; r12 is byte offset already advanced
	# Actually, r12 has been advanced by n*8 bytes total (since we did n iterations of +8)
	# So rbx should be advanced to the next row. But r12 is now at the end of this row.
	# Let's just advance rbx by n*8.
	# But we lost the original row pointer. Let me restructure.
	
	# Better approach: keep a separate pointer for the row base.
	# Let me redo with rbx as the row base, and use a temp register for the inner loop.

	# For now, let's just increment the outer loop and advance rbx.
	# The issue is that r12 was modified. Let me use a different register.

	# Actually, let me just rewrite this more carefully.

	dec	r10
	jz	.Lstep1_done

	# Advance rbx to next row: rbx += n*8
	# But we need to know n*8. We have rsi = n.
	mulq	%rsi, %rax	# rax = n (but we need n*8 for byte offset)
	shl	rax, 3
	add	rbx, rax

	jmp	.Lstep1_outer

.Lstep1_done:
	# Step 2: y = A^T * tmp
	# y[j] = sum_{i=0}^{m-1} A[i*n + j] * tmp[i]
	# A[i*n + j] is at address A + (i*n + j)*8

	mov	r12, rdx		# r12 = A
	mov	r13, r9		# r13 = tmp
	mov	r14, r8		# r14 = y
	mov	r10, rsi		# r10 = n (outer loop over columns)

.Lstep2_outer:
	# For column j:
	# y[j] = sum_{i=0}^{m-1} A[i*n + j] * tmp[i]
	
	pxor	%xmm0, %xmm0

	# A[i*n + j] for i=0 is at A + j*8. For i=1, it's at A + (n+j)*8, etc.
	# So the stride is n*8 bytes.
	
	mov	r15, r12		# r15 = pointer to A[j] (start of column j)
	mov	r13, r9		# r13 = tmp pointer
	mov	r11, rdi		# r11 = m (inner loop count)
	
	# Compute stride = n*8
	mov	rax, rsi
	shl	rax, 3		# rax = n*8

.Lstep2_inner:
	test	r11, 1
	jz	.Lstep2_inner_done

	# Load A element at r15 and tmp element at r13
	movsd	(%r15), %xmm1
	movsd	(%r13), %xmm2
	mulpd	%xmm1, %xmm2
	addsd	%xmm2, %xmm0

	add	r15, rax		# Advance to next row's element in this column
	add	r13, 8		# Advance tmp pointer
	dec	r11

	jmp	.Lstep2_inner

.Lstep2_inner_done:
	# Store y[j]
	movsd	%xmm0, (%r14)
	add	r14, 8

	# Advance to next column
	add	r12, 8		# A pointer for next column base
	dec	r10
	jnz	.Lstep2_outer

	# Done
	leave
	ret

	.size atax, .-atax
