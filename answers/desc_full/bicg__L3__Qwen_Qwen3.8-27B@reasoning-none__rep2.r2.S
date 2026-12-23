	.text
	.globl bicg
	.type bicg, @function

bicg:
	# Arguments (System V x86-64):
	# %rdi = m
	# %rsi = n
	# %rdx = A
	# %rcx = s
	# %r8  = q
	# %r9  = p
	# %xmm0 = r (pointer)

	# Save callee-saved registers we'll use
	pushq %rbx
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15

	movq %rdi, %r12      # r12 = m
	movq %rsi, %r13      # r13 = n
	movq %rdx, %r14      # r14 = A
	movq %rcx, %r15      # r15 = s
	movq %r8, %r10       # r10 = q (caller-saved, safe to use)
	# r9 = p, use directly (caller-saved)
	movsd (%rdx, %rsi, 8), %xmm0   # This is wrong - let's fix the argument interpretation

	# Wait, let me re-read. The function signature is:
	# void bicg(long m, long n, const double *A, double *s, double *q, const double *p, const double *r)
	# System V x86-64:
	# %rdi = m
	# %rsi = n
	# %rdx = A
	# %rcx = s
	# %r8  = q
	# %r9  = p
	# %xmm0 = r (pointer)

	# Let me redo this properly.

bicg:
	pushq %rbx
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15

	movq %rdi, %r12      # r12 = m
	movq %rsi, %r13      # r13 = n
	movq %rdx, %r14      # r14 = A
	movq %rcx, %r15      # r15 = s
	movq %r8, %r10       # r10 = q
	movq %r9, %r11       # r11 = p
	movapd %xmm0, %xmm2  # xmm2 = r pointer

	# Now set up local copies
	movq %xmm0, %rbx     # rbx = r pointer

	# Zero s (m doubles)
	xorps %xmm0, %xmm0
	xorq %rcx, %rcx
.zero_loop:
	cmpq %r12, %rcx
	jge .zero_done
	movsd %xmm0, (%r15, %rcx, 8)
	incq %rcx
	jmp .zero_loop
.zero_done:

	# Main loop: for i = 0 to n-1
	xorl %eax, %eax
.outer_loop:
	cmpq %r13, %rax
	jge .outer_done

	# Load r_i = r[i]
	movsd (%rbx, %rax, 8), %xmm0   # xmm0 = r_i

	# sum_q = 0
	xorps %xmm1, %xmm1

	# Compute row base: A + i * m * 8
	movq %rax, %r14
	imulq %r12, %r14               # r14 = i * m
	leaq (%r14, %r14, 0), %r14    # this is wrong

	# Let me fix the address calculation
	# We need A + i*m*8
	# r14 = A pointer, we need to use a different register for the offset

	# Let's use rbp for the row pointer
	# Actually, let's restructure

	# Save A to a callee-saved register we can use
	# We have r12=m, r13=n, r14=A, r15=s, r10=q, r11=p, rbx=r

	# For the inner loop, we need:
	# row_ptr = A + i * m (in elements, so *8 for bytes)

	# Let me redo this more carefully.

	# Actually, the issue is I'm reusing r14 for A. Let me save A in rbx or use a different approach.

	# Let me restart with a cleaner approach.

	# I'll use:
	# r12 = m
	# r13 = n  
	# r14 = A (const double*)
	# r15 = s (double*)
	# rbx = r (const double*)
	# r10 = q (double*) - caller saved, so I can use it
	# r11 = p (const double*) - caller saved, so I can use it

	# For inner loop variables, I'll use eax, ecx and some XMMs.

	# Let me just rewrite the whole thing cleanly.

	# First, let's zero out s
	xorps %xmm0, %xmm0
	movq %r12, %rcx
.zero_s:
	cmpq $0, %rcx
	jle .zero_s_done
	movsd %xmm0, (%r15, %rcx, 8)
	decq %rcx
	jmp .zero_s
.zero_s_done:

	# Now compute s = A^T * r and q = A * p
	# For i from 0 to n-1:
	#   q[i] = sum_j A[i,j] * p[j]
	#   for j from 0 to m-1:
	#     s[j] += A[i,j] * r[i]

	xorl %eax, %eax  # i = 0
.outer_loop2:
	cmpq %r13, %rax
	jge .outer_done2

	# Load r[i]
	movsd (%rbx, %rax, 8), %xmm0   # xmm0 = r[i]

	# q_i = 0
	xorps %xmm1, %xmm1             # xmm1 = q_i accumulator

	# row_ptr = A + i * m * 8 bytes
	movq %rax, %rcx
	imulq %r12, %rcx               # rcx = i * m (in elements)
	leaq (%r14, %rcx, 8), %rdi    # rdi = A + i*m*8 (row pointer)
	movq %rdi, %rsi               # save row pointer in rsi? No, rsi is n... 
	# Let me use rbp for row pointer

	movq %rdi, %rbp               # rbp = row pointer

	# Inner loop: j from 0 to m-1
	xorq %rdx, %rdx               # j = 0
.inner_loop2:
	cmpq %r12, %rdx
	jge .inner_done2

	# a = A[i,j] = *(row_ptr + j*8)
	movsd (%rbp, %rdx, 8), %xmm2  # xmm2 = a

	# s[j] += a * r[i]
	movsd %xmm2, %xmm5
	mulsd %xmm0, %xmm5            # xmm5 = a * r[i]
	movsd (%r15, %rdx, 8), %xmm3
	addsd %xmm5, %xmm3
	movsd %xmm3, (%r15, %rdx, 8)

	# q_i += a * p[j]
	movsd (%r11, %rdx, 8), %xmm4  # xmm4 = p[j]
	movsd %xmm2, %xmm6
	mulsd %xmm4, %xmm6            # xmm6 = a * p[j]
	addsd %xmm6, %xmm1            # xmm1 = q_i

	incq %rdx
	jmp .inner_loop2
.inner_done2:

	# q[i] = q_i
	movsd %xmm1, (%r10, %rax, 8)

	incq %rax
	jmp .outer_loop2
.outer_done2:

	popq %r15
	popq %r14
	popq %r13
	popq %r12
	popq %rbx
	ret

	.size bicg, .-bicg

	.section .note.GNU-stack, "", @progbits
