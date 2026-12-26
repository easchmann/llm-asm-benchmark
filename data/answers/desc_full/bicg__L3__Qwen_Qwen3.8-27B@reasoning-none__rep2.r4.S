	.text
	.globl bicg
	.type bicg, @function

bicg:
	# Arguments (System V x86-64):
	# %rdi = m
	# %rsi = n
	# %rdx = A (const double*)
	# %rcx = s (double*)
	# %r8  = q (double*)
	# %r9  = p (const double*)
	# %xmm0 = r (const double*) - pointer

	# Save callee-saved registers we'll use
	pushq %rbx
	pushq %rbp
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15

	# Set up local variables
	movq %rdi, %r12      # r12 = m
	movq %rsi, %r13      # r13 = n
	movq %rdx, %r14      # r14 = A (const double*)
	movq %rcx, %r15      # r15 = s (double*)
	movq %r8, %r10       # r10 = q (double*)
	movq %r9, %r11       # r11 = p (const double*)
	movq %xmm0, %rbx     # rbx = r (const double*)

	# We need to compute:
	# s = A^T * r  (s has m elements)
	# q = A * p    (q has n elements)
	#
	# s[j] = sum_{i=0}^{n-1} A[i,j] * r[i]
	# q[i] = sum_{j=0}^{m-1} A[i,j] * p[j]
	#
	# Strategy: iterate over rows i = 0 to n-1
	# For each row i:
	#   - Load r_i = r[i]
	#   - Compute q[i] = dot product of row i of A with p
	#   - For each column j, s[j] += A[i,j] * r_i

	# First, zero out s (m doubles)
	xorps %xmm0, %xmm0
	movq %r12, %rcx
.zero_s:
	cmpq $0, %rcx
	jle .zero_s_done
	movsd %xmm0, (%r15, %rcx, 8)
	decq %rcx
	jmp .zero_s
.zero_s_done:

	# Main loop: for i = 0 to n-1
	xorl %eax, %eax
.outer_loop:
	cmpq %r13, %rax
	jge .outer_done

	# Load r_i = r[i]
	movsd (%rbx, %rax, 8), %xmm0   # xmm0 = r[i]

	# q_i accumulator
	xorps %xmm1, %xmm1             # xmm1 = q_i

	# Compute row pointer: A + i * m (in elements)
	movq %rax, %rcx
	imulq %r12, %rcx               # rcx = i * m (number of elements offset)
	leaq (%r14, %rcx, 8), %rbp    # rbp = A + i*m*8 bytes

	# Inner loop: for j = 0 to m-1
	xorq %rdx, %rdx
.inner_loop:
	cmpq %r12, %rdx
	jge .inner_done

	# Load A[i,j]
	movsd (%rbp, %rdx, 8), %xmm2   # xmm2 = A[i,j]

	# s[j] += A[i,j] * r_i
	movsd %xmm0, %xmm3             # xmm3 = r_i
	mulsd %xmm2, %xmm3             # xmm3 = r_i * A[i,j]
	movsd (%r15, %rdx, 8), %xmm4
	addsd %xmm3, %xmm4
	movsd %xmm4, (%r15, %rdx, 8)

	# q_i += A[i,j] * p[j]
	movsd (%r11, %rdx, 8), %xmm3   # xmm3 = p[j]
	mulsd %xmm2, %xmm3             # xmm3 = A[i,j] * p[j]
	addsd %xmm3, %xmm1              # xmm1 += A[i,j] * p[j]

	incq %rdx
	jmp .inner_loop
.inner_done:

	# Store q[i] = q_i
	movsd %xmm1, (%r10, %rax, 8)

	incq %rax
	jmp .outer_loop
.outer_done:

	# Pop registers and return
	popq %r15
	popq %r14
	popq %r13
	popq %r12
	popq %rbp
	popq %rbx
	ret

	.size bicg, .-bicg

	.section .note.GNU-stack, "", @progbits
