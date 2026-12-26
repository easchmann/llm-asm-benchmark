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
	movq %r8, %r10       # r10 = q (use r10 as scratch for q, caller-saved)
	# r9 = p, use directly (caller-saved)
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
	movq %rax, %r11
	imulq %r12, %r11               # r11 = i * m
	leaq (%r14, %r11, 8), %rdx    # rdx = A + i*m*8

	# Inner loop: for j = 0 to m-1
	xorq %rcx, %rcx
.inner_loop:
	cmpq %r12, %rcx
	jge .inner_done

	# a = A[i*m + j] = [rdx + rcx*8]
	movsd (%rdx, %rcx, 8), %xmm2

	# s[j] += a * r_i
	movsd %xmm2, %xmm5
	mulsd %xmm0, %xmm5             # xmm5 = a * r_i
	movsd (%r15, %rcx, 8), %xmm3
	addsd %xmm5, %xmm3
	movsd %xmm3, (%r15, %rcx, 8)

	# sum_q += a * p[j]
	movsd (%r9, %rcx, 8), %xmm4
	movsd %xmm2, %xmm6
	mulsd %xmm4, %xmm6             # xmm6 = a * p[j]
	addsd %xmm6, %xmm1             # xmm1 = sum_q

	incq %rcx
	jmp .inner_loop
.inner_done:

	# q[i] = sum_q
	movsd %xmm1, (%r10, %rax, 8)

	incq %rax
	jmp .outer_loop
.outer_done:

	# Restore callee-saved registers
	popq %r15
	popq %r14
	popq %r13
	popq %r12
	popq %rbx
	ret

	.size bicg, .-bicg

	.section .note.GNU-stack, "", @progbits
