	.text
	.globl spmv
	.type spmv, @function
spmv:
	# Arguments:
	# %rdi = nrows
	# %rsi = ncols
	# %rdx = rowptr
	# %rcx = col
	# %r8  = val
	# %r9  = x
	# %rsp + 8 = y (first stack arg)
	
	# Save callee-saved registers we will use
	push %rbx
	push %r12
	push %r13
	push %r14
	push %r15
	push %r10
	push %r11
	
	# Load y pointer from stack
	mov (%rsp), %rbx        # %rbx = y pointer (7th arg)
	
	# Now:
	# %rdi = nrows
	# %rsi = ncols
	# %rdx = rowptr
	# %rcx = col
	# %r8  = val
	# %r9  = x
	# %rbx = y
	
	# We'll process each row i from 0 to nrows-1
	# For each row, compute dot product of row i of M with x, store in y[i]
	
	# Use %r12 as row index counter
	mov $0, %r12
    
	# Main loop over rows
.Lrow_loop:
	cmp %rdi, %r12
	je .Ldone
    
	# For row i = %r12:
	# start = rowptr[i], end = rowptr[i+1]
	# We need to compute sum of val[j] * x[col[j]] for j in [start, end)
	
	# Load rowptr[i] and rowptr[i+1]
	# rowptr is long array, so each element is 8 bytes
	mov (%rdx,%r12,8), %r13    # %r13 = rowptr[i]
	mov 8(%rdx,%r12,8), %r14   # %r14 = rowptr[i+1]
	
	# If row is empty (start == end), y[i] = 0.0
	cmp %r13, %r14
	je .Lempty_row
	
	# Non-empty row: compute dot product
	# We'll iterate j from %r13 to %r14-1
	mov %r13, %r15    # %r15 = current index j
	
	# Initialize accumulator to 0
	# We'll use scalar or vectorized approach
	# Let's use a simple scalar loop for correctness, but we can vectorize if we want.
	# Given the constraints, let's do a scalar loop for simplicity and correctness.
	
	movsd $0.0, %xmm0     # accumulator
	
.Linner_loop:
	cmp %r14, %r15
	je .Linner_done
	
	# Load col[j]
	mov (%rcx,%r15,8), %rax   # %rax = col[j]
	
	# Load val[j]
	movsd (%r8,%r15,8), %xmm1   # %xmm1 = val[j]
	
	# Load x[col[j]]
	# x is double array, so element at index %rax is at %r9 + %rax*8
	movsd (%r9,%rax,8), %xmm2   # %xmm2 = x[col[j]]
	
	# Multiply and add
	mulsd %xmm2, %xmm1
	addsd %xmm1, %xmm0
	
	# Increment j
	inc %r15
	jmp .Linner_loop
	
.Linner_done:
	# Store result in y[i]
	# y is double array
	movsd %xmm0, (%rbx,%r12,8)
	
	jmp .Lnext_row
	
.Lempty_row:
	# y[i] = 0.0
	movsd $0.0, (%rbx,%r12,8)
	
.Lnext_row:
	# Increment row index
	inc %r12
	jmp .Lrow_loop

.Ldone:
	# Restore registers and return
	pop %r11
	pop %r10
	pop %r15
	pop %r14
	pop %r13
	pop %r12
	pop %rbx
	ret

	.size spmv, .-spmv
	.section .note.GNU-stack,"",@progbits
