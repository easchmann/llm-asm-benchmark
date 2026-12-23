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
	
	# Save callee-saved registers
	push   %rbp
	push   %rbx
	push   %r12
	push   %r13
	push   %r14
	push   %r15
	push   %r11
	
	movq   %rdi, %r12     # n
	movq   %rsi, %r13     # x1
	movq   %rdx, %r14     # x2
	movq   %rcx, %r15     # y_1
	movq   %r8,  %rbx     # y_2
	movq   %r9,  %r11     # A base
	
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
	imulq  %rcx, %rax     # rax = i * n
	addq   %r11, %rax     # rax = &A[i*n]
	movq   %rax, %r8      # row_ptr = A[i*n]
	
	# Compute y_1 pointer: y_1 + 0 (we'll iterate j)
	movq   %r15, %r9      # y1_ptr = y_1
	
	# For x2: we need A[j*n + i] for j=0..n-1
	# A[j*n + i] = A_base + (j*n + i) * 8
	# = A_base + i*8 + j*(n*8)
	# Precompute A_base + i*8
	movq   %r11, %r10
	movq   %rcx, %rax
	salq   $3, %rax       # rax = i*8
	addq   %rax, %r10     # r10 = A_base + i*8
	
	# Precompute n*8 for column stride
	movq   %r12, %rax
	salq   $3, %rax       # rax = n*8
	movq   %rax, %r10	# wait, we need both. Let me reorganize.
	
	# Actually, let me use a simpler approach with pointers that increment.
	
	# Let me redo this more carefully with incrementing pointers.
	
	# Reset and use a different approach: use two pointers that step through.
	
	# For sum1 (row i of A dotted with y_1):
	#   a_ptr starts at &A[i*n], steps by 8
	#   y1_ptr starts at &y_1[0], steps by 8
	
	# For sum2 (column i of A dotted with y_2):
	#   We need A[j*n + i] for j=0..n-1
	#   Start at &A[0*n + i] = &A[i]
	#   Step by n*8 each time
	
	# Let me set up pointers properly.
	
	# Row i of A: starts at A_base + i*n*8
	movq   %r12, %rax
	imulq  %rcx, %rax     # rax = i*n
	salq   $3, %rax       # rax = i*n*8
	addq   %r11, %rax     # rax = &A[i*n]
	movq   %rax, %r8      # row_ptr = &A[i*n]
	
	# Column i of A: starts at A_base + i*8, steps by n*8
	movq   %rcx, %rax
	salq   $3, %rax       # rax = i*8
	addq   %r11, %rax     # rax = &A[i]
	movq   %rax, %r9      # col_ptr = &A[i]
	
	# Precompute column stride: n*8
	movq   %r12, %rax
	salq   $3, %rax       # rax = n*8
	movq   %rax, %r10     # col_stride = n*8
	
	# y_1 and y_2 start pointers
	movq   %r15, %r11     # wait, r11 is A base. Let me use different regs.
	
	# I'm getting confused. Let me just use a straightforward loop.
	
	# Let me restart the loop body cleanly.
	
	movq   $0, %rdx       # j = 0
	cmpq   %r12, %rdx
	je     .L_after_inner
	
.L_inner_loop:
	# j is in %rdx
	
	# For sum1: A[i*n + j] * y_1[j]
	# offset = (i*n + j) * 8
	movq   %r12, %rax
	imulq  %rcx, %rax     # rax = i*n
	addq   %rdx, %rax     # rax = i*n + j
	salq   $3, %rax       # rax = (i*n+j)*8
	addq   %r11, %rax     # rax = &A[i*n+j]
	movsd  (%rax), %xmm2  # xmm2 = A[i*n+j]
	
	movq   %rdx, %rax
	salq   $3, %rax       # rax = j*8
	addq   %r15, %rax     # rax = &y_1[j]
	movsd  (%rax), %xmm3  # xmm3 = y_1[j]
	
	mulsd  %xmm3, %xmm2   # xmm2 = A[i*n+j] * y_1[j]
	addsd  %xmm2, %xmm0   # sum1 += ...
	
	# For sum2: A[j*n + i] * y_2[j]
	# offset = (j*n + i) * 8
	movq   %r12, %rax
	imulq  %rdx, %rax     # rax = j*n
	addq   %rcx, %rax     # rax = j*n + i
	salq   $3, %rax       # rax = (j*n+i)*8
	addq   %r11, %rax     # rax = &A[j*n+i]
	movsd  (%rax), %xmm2  # xmm2 = A[j*n+i]
	
	movq   %rdx, %rax
	salq   $3, %rax       # rax = j*8
	addq   %rbx, %rax     # rax = &y_2[j]
	movsd  (%rax), %xmm3  # xmm3 = y_2[j]
	
	mulsd  %xmm3, %xmm2   # xmm2 = A[j*n+i] * y_2[j]
	addsd  %xmm2, %xmm1   # sum2 += ...
	
	incq   %rdx
	cmpq   %r12, %rdx
	jl     .L_inner_loop
	
.L_after_inner:
	# Now add to x1[i] and x2[i]
	# x1[i] += sum1
	movq   %rcx, %rax
	salq   $3, %rax       # rax = i*8
	addq   %r13, %rax     # rax = &x1[i]
	movsd  (%rax), %xmm2
	addsd  %xmm0, %xmm2
	movsd  %xmm2, (%rax)
	
	# x2[i] += sum2
	movq   %rcx, %rax
	salq   $3, %rax       # rax = i*8
	addq   %r14, %rax     # rax = &x2[i]
	movsd  (%rax), %xmm2
	addsd  %xmm1, %xmm2
	movsd  %xmm2, (%rax)
	
	incq   %rcx
	cmpq   %r12, %rcx
	jl     .L_outer_loop
	
.L_done:
	popq   %r11
	popq   %r15
	popq   %r14
	popq   %r13
	popq   %r12
	popq   %rbx
	popq   %rbp
	ret
	.size mvt, .-mvt

	.section .note.GNU-stack,"",@progbits
