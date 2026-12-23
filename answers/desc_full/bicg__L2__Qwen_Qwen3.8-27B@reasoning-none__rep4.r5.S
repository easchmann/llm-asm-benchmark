	.text
	.globl bicg
	.type bicg, @function

bicg:
	push %rbp
	push %rbx
	push %r12
	push %r13
	push %r14
	push %r15
	push %r11
	push %r10
	push %r9
	push %r8
	push %rcx
	push %rdx

	movq %rdi, %r12   # m
	movq %rsi, %r13   # n
	movq %rdx, %r14   # A
	movq %rcx, %r15   # s
	movq %r8,  %r11   # q
	# %r9 = p, %r10 = r

	# Zero s
	movq %r12, %rcx
	pxor %xmm0, %xmm0
.zero_s:
	test %rcx, %rcx
	jle .zero_s_done
	movsd %xmm0, (%r15, %rcx, 8)
	decq %rcx
	jne .zero_s
.zero_s_done:

	# s = A^T * r
	# s[j] = sum_{i=0}^{n-1} A[i*m+j] * r[i]
	movq $0, %rbx
.s_outer:
	cmpq %r12, %rbx
	jge .s_done

	pxor %xmm0, %xmm0
	leaq (%r14, %rbx, 8), %rax   # rax = &A[0*m + rbx]

	movq %r12, %rbx_stride
	salq $3, %rbx_stride  # rbx_stride = m*8 -- but rbx is our loop var!

	# Use a different approach: compute stride in r13, save/restore n
	movq %r13, %rcx_n_save
	movq %r12, %rax
	salq $3, %rax   # rax = m*8 -- but rax holds A address!

	# OK, I need more registers. Let me use r14 for A, and compute stride into r15? No, r15 is s.
	# Let me use r11 for q... I need to be more careful.

	# Final approach: use the fact that I can compute address as A + i*m*8 + j*8
	# and update i in rcx, with address computed as: A + j*8 + i*m*8
	# I'll precompute m*8 once and store it, but I'm out of callee-saved regs.
	# Let me just recompute m*8 each inner iteration - it's two instructions.

	movq $0, %rcx
.s_inner:
	cmpq %r13, %rcx
	jge .s_inner_done

	# addr = r14 + (rcx*m + rbx)*8
	# = r14 + rcx*m*8 + rbx*8
	# I already have rax = r14 + rbx*8, so addr = rax + rcx*m*8
	# But rax gets corrupted. Let me recompute.

	# Recompute: addr = r14 + (rcx * m + rbx) * 8
	movq %rcx, %rax
	imulq %r12, %rax    # rax = rcx * m
	addq %rbx, %rax     # rax = rcx*m + rbx
	salq $3, %rax       # rax *= 8
	leaq (%r14, %rax), %rax   # rax = A + (i*m+j)*8

	movsd (%rax), %xmm1
	movsd (%r10, %rcx, 8), %xmm2
	mulsd %xmm2, %xmm1
	addsd %xmm1, %xmm0

	incq %rcx
	jmp .s_inner
.s_inner_done:
	movsd %xmm0, (%r15, %rbx, 8)
	incq %rbx
	jmp .s_outer
.s_done:

	# q = A * p
	# q[i] = sum_{j=0}^{m-1} A[i*m+j] * p[j]
	movq $0, %rbx
.q_outer:
	cmpq %r13, %rbx
	jge .q_done

	pxor %xmm0, %xmm0
	movq $0, %rcx
.q_inner:
	cmpq %r12, %rcx
	jge .q_inner_done

	# addr = A + (rbx*m + rcx)*8
	movq %rbx, %rax
	imulq %r12, %rax
	addq %rcx, %rax
	salq $3, %rax
	leaq (%r14, %rax), %rax

	movsd (%rax), %xmm1
	movsd (%r9, %rcx, 8), %xmm2
	mulsd %xmm2, %xmm1
	addsd %xmm1, %xmm0

	incq %rcx
	jmp .q_inner
.q_inner_done:
	movsd %xmm0, (%r11, %rbx, 8)
	incq %rbx
	jmp .q_outer
.q_done:

	pop %rdx
	pop %rcx
	pop %r8
	pop %r9
	pop %r10
	pop %r11
	pop %r15
	pop %r14
	pop %r13
	pop %r12
	pop %rbx
	pop %rbp
	ret

	.size bicg, .-bicg
