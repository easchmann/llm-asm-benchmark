	.text
	.globl mm3
	.p2align 4
mm3:
	pushq %rbp
	pushq %rbx
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15
	pushq %r11
	pushq %r10

	subq $16, %rsp

	# Save all args to memory for easy access
	movq %rdi, 0(%rsp)        # ni
	movq %rsi, 8(%rsp)        # nj
	movq %rdx, 16(%rsp)       # nk
	movq %rcx, 24(%rsp)       # nl
	movq %r8, 32(%rsp)        # nm
	movq %r9, 40(%rsp)        # E
	movq 8(%rsp+64), 48(%rsp)   # A
	movq 16(%rsp+64), 56(%rsp)  # B
	movq 24(%rsp+64), 64(%rsp)  # F
	movq 32(%rsp+64), 72(%rsp)  # C
	movq 40(%rsp+64), 80(%rsp)  # D
	movq 48(%rsp+64), 88(%rsp)  # G

	# Part 1: E = A * B
	movq 0(%rsp), %r11        # ni
	movq $0, %r10             # i
.L1_i:
	cmpq %r11, %r10
	jge .L1_done
	movq 8(%rsp), %r12        # nj
	movq $0, %r13             # j
.L1_j:
	cmpq %r12, %r13
	jge .L1_next_i
	movq %r10, %rax
	imulq %r12, %rax
	addq %r13, %rax
	movsd $0.0, (40(%rsp))(%rax,8)  # E[i][j]=0 -- wrong, need pointer
	# Let me load E pointer
	movq 40(%rsp), %rbx
	movsd $0.0, (%rbx,%rax,8)
	# k loop
	movq 16(%rsp), %r12       # nk
	movq $0, %r14             # k
.L1_k:
	cmpq %r12, %r14
	jge .L1_j_done
	# A[i][k]
	movq 48(%rsp), %rax       # A
	movq %r10, %rcx
	movq 16(%rsp), %r8        # nk
	imulq %r8, %rcx
	addq %r14, %rcx
	movsd (%rax,%rcx,8), %xmm0
	# B[k][j]
	movq 56(%rsp), %rax       # B
	movq %r14, %rcx
	movq 8(%rsp), %r8         # nj
	imulq %r8, %rcx
	addq %r13, %rcx
	movsd (%rax,%rcx,8), %xmm1
	mulsd %xmm1, %xmm0
	# E[i][j] += product
	movq %r10, %rax
	movq 8(%rsp), %r8
	imulq %r8, %rax
	addq %r13, %rax
	movq 40(%rsp), %rbx
	addsd (%rbx,%rax,8), %xmm0
	movsd %xmm0, (%rbx,%rax,8)
	incl %r14
	jmp .L1_k
.L1_j_done:
	incl %r13
	jmp .L1_j
.L1_next_i:
	incl %r10
	jmp .L1_i
.L1_done:

	# Part 2: F = C * D
	# nj x nm * nm x nl = nj x nl
	movq 8(%rsp), %r11        # nj
	movq $0, %r10             # i
.L2_i:
	cmpq %r11, %r10
	jge .L2_done
	movq 24(%rsp), %r12       # nl
	movq $0, %r13             # j
.L2_j:
	cmpq %r12, %r13
	jge .L2_next_i
	movq %r10, %rax
	imulq %r12, %rax
	addq %r13, %rax
	movq 64(%rsp), %rbx
	movsd $0.0, (%rbx,%rax,8)
	movq 32(%rsp), %r12       # nm
	movq $0, %r14             # k
.L2_k:
	cmpq %r12, %r14
	jge .L2_j_done
	movq 72(%rsp), %rax       # C
	movq %r10, %rcx
	movq 32(%rsp), %r8        # nm
	imulq %r8, %rcx
	addq %r14, %rcx
	movsd (%rax,%rcx,8), %xmm0
	movq 80(%rsp), %rax       # D
	movq %r14, %rcx
	movq 24(%rsp), %r8        # nl
	imulq %r8, %rcx
	addq %r13, %rcx
	movsd (%rax,%rcx,8), %xmm1
	mulsd %xmm1, %xmm0
	movq %r10, %rax
	movq 24(%rsp), %r8
	imulq %r8, %rax
	addq %r13, %rax
	movq 64(%rsp), %rbx
	addsd (%rbx,%rax,8), %xmm0
	movsd %xmm0, (%rbx,%rax,8)
	incl %r14
	jmp .L2_k
.L2_j_done:
	incl %r13
	jmp .L2_j
.L2_next_i:
	incl %r10
	jmp .L2_i
.L2_done:

	# Part 3: G = E * F
	# ni x nj * nj x nl = ni x nl
	movq 0(%rsp), %r11        # ni
	movq $0, %r10             # i
.L3_i:
	cmpq %r11, %r10
	jge .L3_done
	movq 24(%rsp), %r12       # nl
	movq $0, %r13             # j
.L3_j:
	cmpq %r12, %r13
	jge .L3_next_i
	movq %r10, %rax
	imulq %r12, %rax
	addq %r13, %rax
	movq 88(%rsp), %rbx
	movsd $0.0, (%rbx,%rax,8)
	movq 8(%rsp), %r12        # nj
	movq $0, %r14             # k
.L3_k:
	cmpq %r12, %r14
	jge .L3_j_done
	movq 40(%rsp), %rax       # E
	movq %r10, %rcx
	movq 8(%rsp), %r8         # nj
	imulq %r8, %rcx
	addq %r14, %rcx
	movsd (%rax,%rcx,8), %xmm0
	movq 64(%rsp), %rax       # F
	movq %r14, %rcx
	movq 24(%rsp), %r8        # nl
	imulq %r8, %rcx
	addq %r13, %rcx
	movsd (%rax,%rcx,8), %xmm1
	mulsd %xmm1, %xmm0
	movq %r10, %rax
	movq 24(%rsp), %r8
	imulq %r8, %rax
	addq %r13, %rax
	movq 88(%rsp), %rbx
	addsd (%rbx,%rax,8), %xmm0
	movsd %xmm0, (%rbx,%rax,8)
	incl %r14
	jmp .L3_k
.L3_j_done:
	incl %r13
	jmp .L3_j
.L3_next_i:
	incl %r10
	jmp .L3_i
.L3_done:

	addq $16, %rsp
	popl %r10
	popl %r11
	popl %r15
	popl %r14
	popl %r13
	popl %r12
	popl %rbx
	popl %rbp
	ret
