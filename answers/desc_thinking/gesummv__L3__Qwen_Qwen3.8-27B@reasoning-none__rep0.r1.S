# void gesummv(long n, double alpha, double beta,
#              const double *A, const double *B, double *tmp,
#              const double *x, double *y)
#
# System V AMD64 ABI:
#   rdi = n
#   xmm0 = alpha
#   xmm1 = beta
#   rsi = A
#   rdx = B
#   rcx = tmp
#   r8  = x
#   r9  = y

	.text
	.globl gesummv
	.type gesummv, @function

gesummv:
	# Save input registers
	mov %rdi, %rbx        # rbx = n (callee-saved)
	mov %rsi, %r12        # r12 = A (callee-saved)
	mov %rdx, %r13        # r13 = B (callee-saved)
	mov %rcx, %r14        # r14 = tmp (callee-saved, not used)
	mov %r8,  %r15        # r15 = x (callee-saved)
	# r9 = y (caller-saved, can be used freely)
	
	# Save alpha and beta in callee-saved xmm registers
	movapd %xmm0, %xmm6   # xmm6 = alpha
	movapd %xmm1, %xmm7   # xmm7 = beta
	
	# Loop over rows i = 0 to n-1
	mov $0, %r11         # r11 = i
	
.row_loop:
	cmp %rbx, %r11
	je .row_loop_done
	
	# Initialize accumulators
	pxor %xmm2, %xmm2    # sum_A = 0.0
	pxor %xmm3, %xmm3    # sum_B = 0.0
	
	# Precompute pointer to row i of A and B
	mov %r11, %rax
	imul %rbx, %rax      # rax = i * n
	sal $3, %rax         # rax = (i * n) * 8
	add %r12, %rax       # rax = &A[i*n]
	mov %rax, %r10       # r10 = &A[i*n]
	
	mov %r11, %rax
	imul %rbx, %rax
	sal $3, %rax
	add %r13, %rax
	mov %rax, %r8        # r8 = &B[i*n] (reuse r8 since x was saved in r15)
	
	# Pointer to x[0]
	mov %r15, %r9        # r9 = &x[0] (but we need y pointer too... let me use different regs)
	
	# Actually, let me restructure to use r9 for y later
	# For now, set up x pointer
	mov %r15, %r10		# Wait, r10 is already used for A row
	# Let me use rdi as temp for x pointer
	
	mov %r15, %rdi       # rdi = &x[0]
	
	# Inner loop over columns j = 0 to n-1
	mov $0, %r12		# Can't use r12, it's A base. Let me use rdi as counter
	# Better: use a different register for j
	
	# Let me restart the register allocation more carefully
	# I'll use:
	# rbx = n
	# r12 = A
	# r13 = B
	# r14 = tmp (unused)
	# r15 = x
	# r10 = &A[i*n] (current row pointer for A)
	# r11 = i
	# rdi = &B[i*n] or x pointer
	# rsi = y pointer (but rsi was A, now A is in r12)
	# Let me just redo this properly
	
	# Actually, the previous code was mostly correct but had a crash.
	# The issue might be that I was using r11 as the loop counter for j
	# but r11 is also used... wait, in my original code I used r11 for j
	# and r16 for i. Let me check if r16 is callee-saved.
	# No, r16-r18 are not part of the standard 64-bit ABI callee-saved set.
	# The callee-saved integer registers are: rbp, rbx, r12-r15
	# So r16 is caller-saved and cannot be used across the function without saving.
	# That's the bug! I was using r16 without saving it.
	
	# Let me rewrite using only callee-saved registers for values that need to persist
	# Callee-saved: rbx, rbp, r12, r13, r14, r15
	# I need: n, A, B, x, y, alpha, beta, i, j
	# n -> rbx
	# A -> r12
	# B -> r13
	# x -> r14 (instead of r15, let me put y in r15)
	# y -> r15
	# alpha -> xmm6
	# beta -> xmm7
	# i -> need a register, can use rax/r11/etc as they're caller-saved and I'll reload each iteration
	# j -> similar
	
	# Actually, for the outer loop counter i, I can just recompute or use a caller-saved reg
	# since I don't need to preserve it across the entire function, just across iterations.
	# But I do need it to persist within the function. Since I'm not calling anything,
	# I can use any register as long as I don't clobber ones I need.
	
	# Let me use:
	# r11 = i (outer loop counter)
	# rdi = j (inner loop counter)
	# r10 = pointer to current element in A row
	# r9  = pointer to current element in B row
	# r8  = pointer to current element in x
	# rsi = pointer to current element in y (for output)
	
	# But wait, rsi, rdi, r8, r9, r10 are all caller-saved. That's fine since I'm
	# just using them locally within the function.
	
	# Let me start over with a cleaner approach:
	
	# First, let me properly set up all the persistent values
	# I'll redo the entire function
	
	# For now, let me just fix the original approach by saving r16
	# Actually, it's easier to just rewrite cleanly.

	# Let me save the stack frame properly and use callee-saved regs for loop counters
	
	# Save rbp and set up frame
	push %rbp
	mov %rsp, %rbp
	push %rbx
	push %r12
	push %r13
	push %r14
	push %r15
	push %r11
	
	# Load arguments
	mov %rdi, %rbx        # rbx = n
	mov %rsi, %r12        # r12 = A
	mov %rdx, %r13        # r13 = B
	mov %r8,  %r14        # r14 = x
	mov %r9,  %r15        # r15 = y
	# rcx = tmp, ignored
	
	# Save alpha, beta
	movapd %xmm0, %xmm6   # xmm6 = alpha
	movapd %xmm1, %xmm7   # xmm7 = beta
	
	# i = 0
	mov $0, %r11
	
.row_loop:
	cmp %rbx, %r11
	je .row_loop_done
	
	# Accumulators
	pxor %xmm2, %xmm2    # sum_A
	pxor %xmm3, %xmm3    # sum_B
	
	# Set up row pointers
	# &A[i*n]
	mov %r11, %rax
	imul %rbx, %rax
	sal $3, %rax
	add %r12, %rax
	mov %rax, %r10       # r10 = &A[i*n]
	
	# &B[i*n]
	mov %r11, %rax
	imul %rbx, %rax
	sal $3, %rax
	add %r13, %rax
	mov %rax, %r9        # r9 = &B[i*n]
	
	# &x[0]
	mov %r14, %r8        # r8 = &x[0]
	
	# j = 0
	mov $0, %rdi
	
.col_loop:
	cmp %rbx, %rdi
	je .col_loop_done
	
	# Load A element, B element, x element
	movsd (%r10), %xmm4   # xmm4 = A[i*n + j]
	movsd (%r9),  %xmm5   # xmm5 = B[i*n + j]
	movsd (%r8),  %xmm1   # xmm1 = x[j]
	
	# sum_A += A[i*n+j] * x[j]
	mulsd %xmm1, %xmm4
	addsd %xmm4, %xmm2
	
	# sum_B += B[i*n+j] * x[j]
	mulsd %xmm1, %xmm5
	addsd %xmm5, %xmm3
	
	# Advance pointers
	add $8, %r10
	add $8, %r9
	add $8, %r8
	
	inc %rdi
	jmp .col_loop
	
.col_loop_done:
	# y[i] = alpha * sum_A + beta * sum_B
	movapd %xmm6, %xmm0   # xmm0 = alpha
	movapd %xmm7, %xmm1   # xmm1 = beta
	
	mulsd %xmm0, %xmm2    # xmm2 = alpha * sum_A
	mulsd %xmm1, %xmm3    # xmm3 = beta * sum_B
	addsd %xmm3, %xmm2    # xmm2 = alpha*sum_A + beta*sum_B
	
	# Store to y[i]
	# &y[i] = r15 + i*8
	mov %r11, %rax
	sal $3, %rax
	add %r15, %rax
	movsd %xmm2, (%rax)
	
	inc %r11
	jmp .row_loop
	
.row_loop_done:
	pop %r11
	pop %r15
	pop %r14
	pop %r13
	pop %r12
	pop %rbx
	pop %rbp
	ret
	
	.size gesummv, .-gesummv
