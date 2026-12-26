	.text
	.globl bicg
	.type	bicg, @function

bicg:
	# Arguments (SysV AMD64):
	#   %rdi = m
	#   %rsi = n
	#   %rdx = A (const double*)
	#   %rcx = s (double*)
	#   %r8  = q (double*)
	#   %r9  = p (const double*)
	#   %r10 = r (const double*)
	#
	# We need to compute:
	#   s[j] = sum_{i=0}^{n-1} A[i*m+j] * r[i]   for j=0..m-1
	#   q[i] = sum_{j=0}^{m-1} A[i*m+j] * p[j]   for i=0..n-1

	# Save callee-saved registers we'll use
	push %rbp
	mov  %rsp, %rbp
	push %r15
	push %r14
	push %r13
	push %r12
	push %r11

	sub  $32, %rsp  # scratch space

	# Move args to callee-saved / convenient registers
	mov  %rdi, %r12   # r12 = m
	mov  %rsi, %r13   # r13 = n
	mov  %rdx, %r14   # r14 = A
	mov  %rcx, %r15   # r15 = s
	mov  %r8,  %r11   # r11 = q
	# r9 = p, r10 = r -- we'll keep them as is

	# ---------------------------------------------------------
	# Step 1: Initialize s[0..m-1] to 0
	# ---------------------------------------------------------
	mov  %r12, %rcx
	xor  %rax, %rax
	test %rcx, %rcx
	jle  1f
2:
	movsd $0.0, (%r15, %rax, 8)
	incq %rax
	cmpq %r12, %rax
	jl   2b
1:

	# ---------------------------------------------------------
	# Step 2: Compute s = A^T * r
	# s[j] += A[i*m+j] * r[i] for each i
	# ---------------------------------------------------------
	mov  $0, %rax       # rax = i (outer loop, 0 to n-1)
	cmpq %r13, %rax
	jge  .s_done

.s_outer:
	# Load r[i]
	movsd (%r10, %rax, 8), %xmm0   # xmm0 = r[i]

	# Compute row address: A + i*m*8
	movq %r12, %r8       # r8 = m
	imulq %rax, %r8      # r8 = i * m
	leaq (%r14, %r8, 8), %rdx  # rdx = A + (i*m)*8

	# Inner loop over j
	movq $0, %r8       # r8 = j counter (0 to m-1)
	test %r12, %r12
	jle  .s_row_done

.s_inner:
	# s[j] += A[row + j] * r[i]
	# Load A[row + j]
	movsd (%rdx, %r8, 8), %xmm1  # xmm1 = A[i*m + j]
	# Multiply by r[i] (in xmm0)
	mulsd %xmm0, %xmm1
	# Add to s[j]
	addsd (%r15, %r8, 8), %xmm1
	movsd %xmm1, (%r15, %r8, 8)

	incq %r8
	cmpq %r12, %r8
	jl   .s_inner

.s_row_done:
	incq %rax
	cmpq %r13, %rax
	jl   .s_outer

.s_done:

	# ---------------------------------------------------------
	# Step 3: Compute q = A * p
	# q[i] = sum_{j=0}^{m-1} A[i*m+j] * p[j]
	# ---------------------------------------------------------
	mov  $0, %rax   # rax = i (0 to n-1)
	cmpq %r13, %rax
	jge  .q_done

.q_outer:
	# Compute q[i] = sum of A[i*m+j] * p[j] for j=0..m-1
	# First, zero out the accumulator
	xorpd %xmm0, %xmm0

	# row_addr = A + i*m*8
	movq %r12, %r8
	imulq %rax, %r8
	leaq (%r14, %r8, 8), %rdx  # rdx = A + i*m*8

	# Inner loop over j
	movq $0, %rcx  # rcx = j counter
	test %r12, %r12
	jle  .q_inner_done

.q_inner:
	# Load A[i*m+j] and p[j]
	movsd (%rdx, %rcx, 8), %xmm1  # A[i*m+j]
	movsd (%r9,  %rcx, 8), %xmm2  # p[j]
	mulsd %xmm2, %xmm1
	addsd %xmm1, %xmm0

	incq %rcx
	cmpq %r12, %rcx
	jl   .q_inner

.q_inner_done:
	# Store q[i]
	movsd %xmm0, (%r11, %rax, 8)

	incq %rax
	cmpq %r13, %rax
	jl   .q_outer

.q_done:

	# Epilogue
	add  $32, %rsp
	pop  %r11
	pop  %r12
	pop  %r13
	pop  %r14
	pop  %r15
	pop  %rbp
	ret

	.size bicg, .-bicg
