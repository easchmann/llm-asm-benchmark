	.text
	.globl mvt
	.type mvt, @function
mvt:
	# void mvt(long n, double *x1, double *x2, const double *y_1, const double *y_2, const double *A)
	# rdi = n
	# rsi = x1
	# rdx = x2
	# rcx = y_1
	# r8  = y_2
	# r9  = A
	#
	# Compute:
	#   x1[i] += sum_j A[i*n + j] * y_1[j]
	#   x2[i] += sum_j A[j*n + i] * y_2[j]   (i.e., (A^T y_2)[i] = sum_j A[j*n+i] * y_2[j])
	#
	# We'll do two passes or interleave. Let's do it in a simple loop over i.
	# For each i from 0 to n-1:
	#   Compute dot product of row i of A with y_1 -> add to x1[i]
	#   Compute dot product of column i of A with y_2 -> add to x2[i]
	#
	# Column i of A: A[j*n + i] for j=0..n-1
	#
	# We'll use scalar operations with SSE2 for simplicity and correctness.
	# n can be any positive integer.
	
	# Save callee-saved registers we'll use
	push   %rbp
	push   %rbx
	push   %r12
	push   %r13
	push   %r14
	push   %r15
	leaq   (%rsp), %rbp
	
	movq   %rdi, %r12     # n
	movq   %rsi, %r13     # x1
	movq   %rdx, %r14     # x2
	movq   %rcx, %r15     # y_1
	movq   %r8,  %rbx     # y_2
	movq   %r9,  %r10     # A (temporary)
	
	# We need a register for A base
	movq   %r9, %r11      # A base
	# Actually, let me reassign:
	# r12 = n
	# r13 = x1
	# r14 = x2
	# r15 = y_1
	# rbx  = y_2
	# r11  = A base
	
	movq   $0, %rcx       # i = 0
	cmpq   %r12, %rcx
	je     .L_done
	
.L_outer_loop:
	# i is in %rcx
	# Compute x1[i] += sum_j A[i*n + j] * y_1[j]
	# and x2[i] += sum_j A[j*n + i] * y_2[j]
	
	# Initialize accumulators
	pxor   %xmm0, %xmm0   # sum1 = 0.0
	pxor   %xmm1, %xmm1   # sum2 = 0.0
	
	# Compute row pointer for A: A[i*n]
	movq   %r12, %rax
	mulq   %rcx, %rax     # rax = i * n
	addq   %r11, %rax     # rax = &A[i*n]
	movq   %rax, %r8      # row_ptr = A[i*n]
	
	# Compute y_1 pointer: y_1 + 0 (we'll iterate j)
	movq   %r15, %r9      # y1_ptr = y_1
	
	# For x2: we need A[j*n + i] for j=0..n-1
	# Start with j=0: A[0*n + i] = A[i]
	movq   %r11, %r10
	addq   %rcx, %r10     # col_ptr_start = &A[0*n + i] = &A[i]
	
	movq   $0, %rdx       # j = 0
	cmpq   %r12, %rdx
	je     .L_after_inner1
	je     .L_after_inner2
	
.L_inner_loop:
	# j is in %rdx
	# For sum1: A[row_ptr + j] * y1[j]
	# A[i*n + j] is at row_ptr + 8*j
	movq   %r12, %rax     # temp, we already have row_ptr in r8
	# row_ptr + 8*j
	movq   %rdx, %rax
	salq   $3, %rax       # rax = 8*j
	addq   %r8, %rax      # rax = &A[i*n + j]
	movsd  (%rax), %xmm2  # xmm2 = A[i*n+j]
	
	movq   %rdx, %rax
	salq   $3, %rax       # rax = 8*j
	addq   %r9, %rax      # rax = &y1[j]
	movsd  (%rax), %xmm3  # xmm3 = y1[j]
	
	mulsd  %xmm3, %xmm2   # xmm2 = A[i*n+j] * y1[j]
	addsd  %xmm2, %xmm0   # sum1 += ...
	
	# For sum2: A[j*n + i] * y2[j]
	# col_ptr = A[j*n + i]. At j=0, it's A[i]. Each step j->j+1 adds n*8 bytes.
	movq   %rdx, %rax
	salq   $3, %rax       # rax = 8*j
	addq   %r10, %rax     # rax = &A[j*n + i]  -- wait, this isn't right.
	# Actually, A[j*n + i] = A_base + (j*n + i)*8
	# = A_base + i*8 + j*n*8
	# Let me redo: col_ptr for row j is A_base + (j*n + i)*8
	# = A_base + i*8 + j*(n*8)
	
	# Let me use a different approach. Precompute A_base + i*8, then add j*n*8.
	# Actually, let me just compute it directly each iteration.
	
	# A[j*n + i]: offset = (j*n + i) * 8
	movq   %rdx, %rax
	mulq   %r12, %rax     # rax = j*n
	addq   %rcx, %rax     # rax = j*n + i
	salq   $3, %rax       # rax = 8*(j*n + i)
	addq   %r11, %rax     # rax = &A[j*n + i]
	movsd  (%rax), %xmm2  # xmm2 = A[j*n + i]
	
	movq   %rdx, %rax
	salq   $3, %rax       # rax = 8*j
	addq   %rbx, %rax     # rax = &y2[j]
	movsd  (%rax), %xmm3  # xmm3 = y2[j]
	
	mulsd  %xmm3, %xmm2   # xmm2 = A[j*n+i] * y2[j]
	addsd  %xmm2, %xmm1   # sum2 += ...
	
	incq   %rdx
	cmpq   %r12, %rdx
	jl     .L_inner_loop
	
.L_after_inner1:
	# Now add to x1[i] and x2[i]
	# x1[i] += sum1
	movq   %rcx, %rax
	salq   $3, %rax       # rax = 8*i
	addq   %r13, %rax     # rax = &x1[i]
	movsd  (%rax), %xmm2
	addsd  %xmm0, %xmm2
	movsd  %xmm2, (%rax)
	
	# x2[i] += sum2
	movq   %rcx, %rax
	salq   $3, %rax       # rax = 8*i
	addq   %r14, %rax     # rax = &x2[i]
	movsd  (%rax), %xmm2
	addsd  %xmm1, %xmm2
	movsd  %xmm2, (%rax)
	
.L_after_inner2:
	incq   %rcx
	cmpq   %r12, %rcx
	jl     .L_outer_loop
	
.L_done:
	popq   %r15
	popq   %r14
	popq   %r13
	popq   %r12
	popq   %rbx
	popq   %rbp
	ret
	.size mvt, .-mvt

	.section .note.GNU-stack,"",@progbits
